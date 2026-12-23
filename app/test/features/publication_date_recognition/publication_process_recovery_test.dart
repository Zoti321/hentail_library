import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:image/image.dart' as img;

import '../../frb_wire/frb_wire_harness.dart';

/// Real process loss at the public OCR request boundary. No model inference or
/// fabricated OCR observations are needed to leave a request outstanding.
void main() {
  const enabled = bool.fromEnvironment('OCR_PROCESS_RECOVERY');
  final phase = Platform.environment['OCR_PROCESS_RECOVERY_PHASE'];
  const task = 'synthetic-process-recovery';
  final availability = jsonEncode({
    'Ready': {
      'backend': 'process-recovery-transport',
      'backend_version': '1',
      'model': null,
      'model_version': null,
      'model_sha256': null,
    },
  });
  test(
    'forced process exit preserves interrupted attempt until explicit retry',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'ocr-process-recovery-',
      );
      final marker = File('${root.path}/running.json');
      Future<void> terminate(Process child, String childPhase) async {
        final pidFile = File('${root.path}/$childPhase.pid');
        if (await pidFile.exists()) {
          final childPid = int.parse(await pidFile.readAsString());
          if (childPid != pid) Process.killPid(childPid, ProcessSignal.sigkill);
        }
        child.kill(ProcessSignal.sigkill);
      }

      Future<(Process, Future<String>)> launch(String childPhase) async {
        final child = await Process.start(
          'flutter',
          [
            'test',
            '--no-pub',
            'test/features/publication_date_recognition/publication_process_recovery_test.dart',
            '--plain-name',
            'recovery child phase',
            '--dart-define=OCR_PROCESS_RECOVERY=true',
          ],
          workingDirectory: Directory.current.path,
          runInShell: Platform.isWindows,
          environment: {
            'OCR_PROCESS_RECOVERY_PHASE': childPhase,
            'OCR_PROCESS_RECOVERY_ROOT': root.path,
          },
        );
        final output = Future.wait([
          child.stdout.transform(utf8.decoder).join(),
          child.stderr.transform(utf8.decoder).join(),
        ]).then((parts) => parts.join('\n'));
        return (child, output);
      }

      final (first, firstOutput) = await launch('interrupt');
      var firstAlive = true;
      final firstExit = first.exitCode.then((code) {
        firstAlive = false;
        return code;
      });
      addTearDown(() async {
        if (firstAlive) await terminate(first, 'interrupt');
      });
      final deadline = DateTime.now().add(const Duration(minutes: 2));
      while (!await marker.exists() &&
          firstAlive &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(
        await marker.exists(),
        isTrue,
        reason: firstAlive
            ? 'Child must persist Running before kill'
            : await firstOutput,
      );
      final running =
          jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
      final nativePid = running['pid'] as int;
      expect(nativePid, isNot(pid));
      expect(running['state'], 'Running');
      expect(Process.killPid(nativePid, ProcessSignal.sigkill), isTrue);
      await firstExit.timeout(const Duration(seconds: 30));
      // The first child was killed, so its nonzero runner result is expected.
      await firstOutput;
      final (second, secondOutput) = await launch('reopen');
      var secondAlive = true;
      final secondExit = second.exitCode.then((code) {
        secondAlive = false;
        return code;
      });
      addTearDown(() async {
        if (secondAlive) await terminate(second, 'reopen');
      });
      final exitCode = await secondExit.timeout(const Duration(minutes: 2));
      final output = await secondOutput;
      expect(exitCode, 0, reason: output);
      final summary = jsonDecode(
        await File('${root.path}/recovered.json').readAsString(),
      ) as Map<String, dynamic>;
      expect(summary['state'], 'Interrupted');
      expect(summary['requests_before_retry'], 0);
      expect(summary['attempts_after_retry'], 2);
      expect(summary['original_attempt_preserved'], isTrue);
      expect(summary['metadata_unchanged'], isTrue);
      // ignore: avoid_print
      print('Process recovery: ${jsonEncode(summary)}');
    },
    skip: !enabled || phase != null,
    timeout: const Timeout(Duration(minutes: 6)),
  );

  test(
    'recovery child phase',
    () async {
      final root = Directory(
        Platform.environment['OCR_PROCESS_RECOVERY_ROOT']!,
      );
      // Publish the actual tester PID before native initialization, so the
      // controller can terminate it if initialization or a later query hangs.
      final pidStaging = File('${root.path}/$phase.pid.staging');
      await pidStaging.writeAsString('$pid', flush: true);
      await pidStaging.rename('${root.path}/$phase.pid');
      await initRustLibForWireTest();
      initDbFrb(appDataDir: root.path, dbFileName: 'recovery');
      if (phase == 'interrupt') {
        final resources = await Directory('${root.path}/resources').create();
        final book = await Directory('${resources.path}/synthetic-book')
            .create();
        await File('${book.path}/001.png')
            .writeAsBytes(img.encodePng(img.Image(width: 64, height: 64)));
        final library = createLocalLibraryFrb(rootPath: resources.path);
        await syncLibraryFrb(
          handle: createSyncHandleFrb(),
          scanMode: SyncScanModeDto.full,
          syncAll: false,
          targetLibraryId: library.libraryId,
          credentials: [],
        ).drain<void>();
        final comicId = comicIdFromPathFrb(rawPath: book.path);
        expect((await findComicByIdFrb(comicId: comicId))!.publishedAt, isNull);
        await startPublicationDateRecognitionFrb(
          configJson: jsonEncode({
            'request_id': task,
            'library_id': library.libraryId,
            'comic_ids': [comicId],
            'trailing_pages': 10,
            'require_confirmation': false,
          }),
        );
        await for (final event in runPublicationDateRecognitionFrb(
          taskId: task,
          availabilityJson: availability,
        )) {
          if (event.requestJson == null) continue;
          expect(event.imageBytes, isNotEmpty);
          final report = jsonDecode(
            await publicationDateReportFrb(taskId: task),
          ) as Map<String, dynamic>;
          expect(report['state'], 'Running');
          expect(report['entries'], hasLength(1));
          final staging = File('${root.path}/running.staging.json');
          await staging.writeAsString(
            jsonEncode({
              'pid': pid,
              'state': report['state'],
              'comic_id': comicId,
              'attempt': (report['entries'] as List).single,
            }),
            flush: true,
          );
          await staging.rename('${root.path}/running.json');
          // Deliberately never submit the outstanding OCR request. The controller
          // kills this process without disposing FRB or closing the database.
          await Completer<void>().future;
        }
        fail('Controller must kill the process while OCR is outstanding');
      } else {
        expect(phase, 'reopen');
        final marker = jsonDecode(
          await File('${root.path}/running.json').readAsString(),
        ) as Map<String, dynamic>;
        final comicId = marker['comic_id'] as String;
        final reports = await listPublicationDateReportsFrb();
        expect(reports, hasLength(1));
        final reopened = jsonDecode(reports.single) as Map<String, dynamic>;
        expect(reopened['state'], 'Interrupted');
        final original =
            (reopened['entries'] as List).single as Map<String, dynamic>;
        expect(original, marker['attempt']);
        expect(original['outcome'], 'Unfinished');
        expect(original['result'], isNull);
        expect(original['decisions'], isEmpty);
        var requests = 0;
        await for (final event in runPublicationDateRecognitionFrb(
          taskId: task,
          availabilityJson: availability,
        )) {
          if (event.requestJson != null) requests++;
        }
        expect(
          requests,
          0,
          reason: 'Reopening must not resume an interrupted task',
        );
        final unchanged = jsonDecode(
          await publicationDateReportFrb(taskId: task),
        );
        expect(unchanged, reopened);
        final retried = jsonDecode(
          await retryPublicationDateRecognitionFrb(
            taskId: task,
            comicIds: [comicId],
          ),
        ) as Map<String, dynamic>;
        expect(retried['state'], 'Pending');
        final entries = (retried['entries'] as List)
            .cast<Map<String, dynamic>>();
        expect(entries, hasLength(2));
        expect(entries.first, original);
        expect(entries.last['attempt'], 2);
        expect(entries.last['result'], isNull);
        expect(entries.last['decisions'], isEmpty);
        final comic = (await findComicByIdFrb(comicId: comicId))!;
        expect(comic.publishedAt, isNull);
        expect(comic.locks.publishedAt, isFalse);
        await File('${root.path}/recovered.json').writeAsString(
          jsonEncode({
            'state': reopened['state'],
            'requests_before_retry': requests,
            'attempts_after_retry': entries.length,
            'original_attempt_preserved': true,
            'metadata_unchanged': true,
          }),
          flush: true,
        );
      }
    },
    skip: !enabled || phase == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
