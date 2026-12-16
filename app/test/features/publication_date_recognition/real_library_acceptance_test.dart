import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_model_store.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:path/path.dart' as p;

import '../../frb_wire/frb_wire_harness.dart';

/// Opt-in acceptance against user-authorized copies, never the installed app profile.
/// The private manifest and all OCR output stay outside the repository.
void main() {
  const manifestPath = String.fromEnvironment('OCR_LIBRARY_MANIFEST');
  const modelSource = String.fromEnvironment('OCR_MODEL_SOURCE');
  const outputRoot = String.fromEnvironment('OCR_LIBRARY_OUTPUT');
  const existingRun = String.fromEnvironment('OCR_LIBRARY_EXISTING_RUN');
  const verifyReview = bool.fromEnvironment('OCR_LIBRARY_VERIFY_REVIEW');
  test(
    'real copied Library produces reviewable evidence without changing confirmed dates',
    () async {
      final manifestFile = File(manifestPath).absolute;
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final samples = (manifest['samples'] as List)
          .cast<Map<String, dynamic>>()
          // Website-assembled EPUB metadata dates are not first-publication truth.
          .where((sample) => sample['resource_type'] != 'epub')
          .toList(growable: false);
      expect(samples, isNotEmpty);
      final resources = Directory(
        p.dirname(samples.first['copied_path'] as String),
      ).absolute;
      for (final sample in samples) {
        final original = File(sample['source_path'] as String).absolute.path;
        final copy = File(sample['copied_path'] as String).absolute;
        expect(p.equals(original, copy.path), isFalse);
        expect(p.isWithin(manifestFile.parent.path, copy.path), isTrue);
        expect(p.dirname(copy.path), resources.path);
        expect(
          (await sha256.bind(copy.openRead()).first).toString(),
          sample['sha256'],
        );
      }
      final run = await Directory(
        outputRoot.isEmpty ? manifestFile.parent.path : outputRoot,
      ).createTemp('workflow-acceptance-');
      await initRustLibForWireTest();
      initDbFrb(appDataDir: run.path, dbFileName: 'acceptance');
      final library = createLocalLibraryFrb(
        rootPath: resources.path,
        name: 'Private acceptance copies',
      );
      await syncLibraryFrb(
        handle: createSyncHandleFrb(),
        scanMode: SyncScanModeDto.full,
        syncAll: false,
        targetLibraryId: library.libraryId,
        credentials: [],
      ).drain<void>();
      final expected = <String, Map<String, dynamic>>{};
      for (final sample in samples) {
        final comicId = comicIdFromPathFrb(
          rawPath: sample['copied_path'] as String,
        );
        expect(await findComicByIdFrb(comicId: comicId), isNotNull);
        if (!verifyReview) {
          updateComicUserMetaFrb(
            comicId: comicId,
            meta: UpdateComicUserMetaFrbDto(
              publishedAt: sample['expected_published_at_ms'] as int,
            ),
          );
        }
        expected[comicId] = sample;
      }
      final modelRoot = await Directory(p.join(run.path, 'models')).create();
      final bundle = await Directory(
        p.join(modelRoot.path, 'bundle-acceptance'),
      ).create();
      for (final asset in OcrModelStore.assets) {
        await File(p.join(modelSource, asset.name))
            .copy(p.join(bundle.path, asset.name));
      }
      await File(p.join(modelRoot.path, 'current.json')).writeAsString(
        jsonEncode({
          'version': OcrModelStore.version,
          'directory': 'bundle-acceptance',
        }),
      );
      final engine = OfflineOcrEngine(modelRoot: modelRoot);
      addTearDown(engine.dispose);
      final availability = await engine.availabilityJson();
      expect(jsonDecode(availability), contains('Ready'));
      final taskId =
          'private-acceptance-${DateTime.now().microsecondsSinceEpoch}';
      await startPublicationDateRecognitionFrb(
        configJson: jsonEncode({
          'request_id': taskId,
          'library_id': library.libraryId,
          'comic_ids': expected.keys.toList(),
          'trailing_pages': 10,
          'require_confirmation': true,
        }),
      );
      final watch = Stopwatch()..start();
      var pages = 0;
      Map<String, dynamic>? report;
      await for (final event in runPublicationDateRecognitionFrb(
        taskId: taskId,
        availabilityJson: availability,
      )) {
        if (event.requestJson != null) {
          final result = await engine.recognize(
            event.requestJson!,
            event.imageBytes,
          );
          expect(await submitPublicationDateOcrFrb(resultJson: result), isTrue);
          pages++;
          if (pages % 10 == 0) {
            // ignore: avoid_print
            print(
              'Private acceptance: $pages pages, ${watch.elapsed.inSeconds}s',
            );
          }
        }
        if (event.reportJson != null) {
          report = jsonDecode(event.reportJson!) as Map<String, dynamic>;
          await File(p.join(run.path, 'report.json'))
              .writeAsString(event.reportJson!);
        }
      }
      expect(report, isNotNull);
      expect(report!['state'], 'Complete');
      final classifications = <String, int>{};
      final comparisons = <Map<String, dynamic>>[];
      for (final entry
          in (report['entries'] as List).cast<Map<String, dynamic>>()) {
        final snapshot = entry['snapshot'] as Map<String, dynamic>;
        final id = snapshot['comic_id'] as String;
        final sample = expected[id]!;
        final result = entry['result'] as Map<String, dynamic>?;
        final extraction = result?['extraction'] as Map<String, dynamic>?;
        final automatic = extraction?['automatic_date'] as int?;
        final automaticDate = automatic == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                automatic,
                isUtc: true,
              ).toIso8601String().substring(0, 10);
        final classification = automaticDate == null
            ? entry['outcome'] as String
            : automaticDate == sample['expected_date_utc']
            ? 'matching'
            : 'mismatch';
        classifications.update(
          classification,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
        comparisons.add({
          'sample_id': sample['sample_id'],
          'comic_id': id,
          'expected': sample['expected_date_utc'],
          'automatic_candidate': automaticDate,
          'classification': classification,
          'errors': result?['errors'],
          'candidate_count': (extraction?['candidates'] as List?)?.length ?? 0,
        });
        final after = (await findComicByIdFrb(comicId: id))!;
        expect(
          after.publishedAt,
          verifyReview ? null : sample['expected_published_at_ms'],
        );
        expect(after.locks.publishedAt, !verifyReview);
        expect(entry['decisions'], isEmpty);
        if (verifyReview) {
          final candidates =
              (extraction?['candidates'] as List<dynamic>?) ?? [];
          final candidate = candidates.indexWhere(
            (dynamic value) =>
                (value as Map<String, dynamic>)['normalized_date'] ==
                sample['expected_date_utc'],
          );
          expect(
            candidate,
            greaterThanOrEqualTo(0),
            reason: sample['sample_id'] as String,
          );
          expect(entry['outcome'], 'ReviewNeeded');
          final decision = jsonEncode([
            {
              'decision_id': 'manual-$id',
              'task_id': taskId,
              'comic_id': id,
              'attempt': entry['attempt'],
              'allow_overwrite': false,
              'action': {
                'Accept': {'candidate_index': candidate},
              },
            },
          ]);
          final applied = await reviewPublicationDateRecognitionFrb(
            decisionsJson: decision,
          );
          final repeated = await reviewPublicationDateRecognitionFrb(
            decisionsJson: decision,
          );
          expect(jsonDecode(repeated), jsonDecode(applied));
          final receipt = jsonDecode(applied) as Map<String, dynamic>;
          expect(receipt['failures'], isEmpty);
          expect((receipt['receipts'] as List).single['outcome'], 'Applied');
          final saved = (await findComicByIdFrb(comicId: id))!;
          expect(saved.publishedAt, sample['expected_published_at_ms']);
          expect(saved.locks.publishedAt, isTrue);
        }
      }
      final summary = {
        'platform': Platform.operatingSystem,
        'runtime': jsonDecode(availability),
        'samples': samples.length,
        'excluded_types': ['epub'],
        'pages': pages,
        'elapsed_ms': watch.elapsedMilliseconds,
        'classifications': classifications,
        'comparisons': comparisons,
        'report_path': p.join(run.path, 'report.json'),
        'metadata_preserved': true,
        'manual_review_verified': verifyReview,
      };
      final summaryPath = p.join(run.path, 'summary.json');
      await File(summaryPath)
          .writeAsString(const JsonEncoder.withIndent('  ').convert(summary));
      // ignore: avoid_print
      print(
        jsonEncode({
          'private_summary': summaryPath,
          'classifications': classifications,
          'pages': pages,
          'elapsed_ms': watch.elapsedMilliseconds,
        }),
      );
      // Accuracy is measured and reported, rather than asserting a fabricated recall threshold.
      expect((report['entries'] as List).length, samples.length);
    },
    skip: manifestPath.isEmpty || modelSource.isEmpty || existingRun.isNotEmpty,
    timeout: const Timeout(Duration(minutes: 30)),
  );
  test(
    'interrupted private real Library run reopens without resuming or changing metadata',
    () async {
      final manifestFile = File(manifestPath).absolute;
      final run = Directory(existingRun).absolute;
      expect(p.isWithin(manifestFile.parent.path, run.path), isTrue);
      final manifest =
          jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>;
      final samples = (manifest['samples'] as List)
          .cast<Map<String, dynamic>>()
          .where((sample) => sample['resource_type'] != 'epub')
          .toList();
      final byName = {
        for (final sample in samples)
          p.basename(sample['copied_path'] as String): sample,
      };
      await initRustLibForWireTest();
      initDbFrb(appDataDir: run.path, dbFileName: 'acceptance');
      final reports = await listPublicationDateReportsFrb();
      expect(reports, hasLength(1));
      final report = jsonDecode(reports.single) as Map<String, dynamic>;
      expect(report['state'], 'Interrupted');
      final comparisons = <Map<String, dynamic>>[];
      final classifications = <String, int>{};
      var completed = 0;
      var observedPages = 0;
      for (final entry
          in (report['entries'] as List).cast<Map<String, dynamic>>()) {
        final snapshot = entry['snapshot'] as Map<String, dynamic>;
        final sample = byName[p.basename(snapshot['path'] as String)]!;
        final result = entry['result'] as Map<String, dynamic>?;
        final extraction = result?['extraction'] as Map<String, dynamic>?;
        final automatic = extraction?['automatic_date'] as int?;
        final automaticDate = automatic == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                automatic,
                isUtc: true,
              ).toIso8601String().substring(0, 10);
        final classification = result == null
            ? 'NotMeasured'
            : automaticDate == null
            ? entry['outcome'] as String
            : automaticDate == sample['expected_date_utc']
            ? 'matching'
            : 'mismatch';
        classifications.update(classification, (n) => n + 1, ifAbsent: () => 1);
        if (result != null) {
          completed++;
          observedPages += (result['observations'] as List).length;
          expect(
            (result['observations'] as List).length +
                (result['errors'] as List).length,
            greaterThanOrEqualTo(10),
          );
        }
        comparisons.add({
          'sample_id': sample['sample_id'],
          'format': sample['resource_type'],
          'expected': sample['expected_date_utc'],
          'automatic_candidate': automaticDate,
          'classification': classification,
          'entry_outcome': entry['outcome'],
          'errors': result?['errors'],
          'candidate_count': (extraction?['candidates'] as List?)?.length ?? 0,
        });
        final after = (await findComicByIdFrb(
          comicId: snapshot['comic_id'] as String,
        ))!;
        expect(after.publishedAt, sample['expected_published_at_ms']);
        expect(after.locks.publishedAt, isTrue);
        expect(entry['decisions'], isEmpty);
      }
      expect(completed, greaterThanOrEqualTo(2));
      final summary = {
        'platform': Platform.operatingSystem,
        'state': report['state'],
        'captured_samples': samples.length,
        'completed_samples': completed,
        'unfinished_samples': samples.length - completed,
        'observed_pages': observedPages,
        'classifications': classifications,
        'comparisons': comparisons,
        'metadata_preserved': true,
        'recognition_resumed': false,
        'excluded_types': ['epub'],
      };
      await File(p.join(run.path, 'interrupted-report.json'))
          .writeAsString(reports.single);
      final summaryPath = p.join(run.path, 'interrupted-summary.json');
      await File(summaryPath)
          .writeAsString(const JsonEncoder.withIndent('  ').convert(summary));
      // ignore: avoid_print
      print(
        jsonEncode({
          'private_summary': summaryPath,
          'completed': completed,
          'classifications': classifications,
        }),
      );
      // Reopening again remains a pure query; no additional attempt is created.
      final reopened = jsonDecode(
        await publicationDateReportFrb(taskId: report['task_id'] as String),
      ) as Map<String, dynamic>;
      expect((reopened['entries'] as List).length, samples.length);
    },
    skip: existingRun.isEmpty || manifestPath.isEmpty,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
