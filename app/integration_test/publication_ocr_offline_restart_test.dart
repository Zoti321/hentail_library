import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_model_store.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:hentai_library/src/rust/frb_generated.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Install this target once. Launch to prepare, force-stop, disable OS networks,
/// create `verify-offline` in the printed artifact directory, then relaunch the
/// SAME installed APK. Host network-state evidence must accompany result.json.
/// Build with INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false when driving
/// launches directly with adb rather than instrumentation/flutter drive.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('OCR_OFFLINE_RESTART');
  testWidgets(
    'prepared models reopen in a fresh offline process',
    (tester) async {
      await tester.runAsync(() async {
        final support = await getApplicationSupportDirectory();
        final artifacts = await Directory(
          p.join(support.path, 'ocr-offline-restart-acceptance'),
        ).create(recursive: true);
        final prepared = File(p.join(artifacts.path, 'prepared.json'));
        final result = File(p.join(artifacts.path, 'result.json'));
        final control = File(p.join(artifacts.path, 'verify-offline'));
        final verification = await control.exists();
        final started = DateTime.now().toUtc().toIso8601String();
        Map<String, Object?>? preparation;
        Future<void> record(Map<String, Object?> data) async {
          await result.writeAsString(
            '${const JsonEncoder.withIndent('  ').convert({'schema_version': 1, 'pid': pid, 'started_utc': started, 'platform': Platform.operatingSystem, 'os_version': Platform.operatingSystemVersion, 'phase': verification ? 'verify-offline' : 'prepare', ...data})}\n',
            flush: true,
          );
        }

        // ignore: avoid_print
        print('OCR_OFFLINE_RESTART_ARTIFACTS ${artifacts.path}');
        final engine = OfflineOcrEngine();
        final gateway = FrbPublicationRecognitionGateway(engine);
        final previous = HttpOverrides.current;
        try {
          if (verification) {
            if (!await prepared.exists()) {
              throw StateError(
                'Missing prepared.json: offline verification never prepares models',
              );
            }
            preparation = (jsonDecode(
              await prepared.readAsString(),
            ) as Map<String, dynamic>);
            expect(
              preparation['pid'],
              isNot(pid),
              reason: 'Host must force-stop and relaunch',
            );
            HttpOverrides.global = _RejectHttp();
          } else {
            if (await prepared.exists()) {
              throw StateError(
                'Already prepared: create verify-offline and relaunch; refusing to replace evidence',
              );
            }
            await gateway.prepare();
          }
          final availability = jsonDecode(
            await engine.availabilityJson(),
          ) as Map<String, dynamic>;
          expect(availability, contains('Ready'));
          final provenance = availability['Ready'];
          if (verification) {
            expect(
              availability,
              preparation!['availability'],
              reason: 'Reopened runtime and pinned model identities must match preparation',
            );
          }
          if (!verification) {
            await gateway.dispose();
            await prepared.writeAsString(
              '${jsonEncode({'pid': pid, 'prepared_utc': started, 'availability': availability, 'model_bytes': OcrModelStore.totalBytes})}\n',
              flush: true,
            );
            await record({'status': 'PREPARED', 'availability': availability});
            // ignore: avoid_print
            print('OCR_OFFLINE_RESTART_PREPARED');
            return;
          }
          final root = await Directory.systemTemp.createTemp(
            'eromi-offline-restart-',
          );
          final resources = await Directory(p.join(root.path, 'resources'))
              .create();
          final book = await Directory(p.join(resources.path, 'first-edition'))
              .create();
          final image = img.Image(width: 1100, height: 220);
          img.fill(image, color: img.ColorRgb8(255, 255, 255));
          img.drawString(
            image,
            'First published: 2022-06-17',
            font: img.arial48,
            x: 24,
            y: 64,
            color: img.ColorRgb8(0, 0, 0),
          );
          await File(p.join(book.path, '001.png'))
              .writeAsBytes(img.encodePng(image));
          await RustLib.init();
          initDbFrb(appDataDir: root.path, dbFileName: 'isolated');
          final library = createLocalLibraryFrb(rootPath: resources.path);
          await syncLibraryFrb(
            handle: createSyncHandleFrb(),
            scanMode: SyncScanModeDto.full,
            syncAll: false,
            targetLibraryId: library.libraryId,
            credentials: [],
          ).drain<void>();
          final comicId = comicIdFromPathFrb(rawPath: book.path);
          final task = await gateway.start(
            libraryId: library.libraryId,
            comicIds: [comicId],
            trailingPages: 1,
            requireConfirmation: true,
          );
          final report = await gateway.run(task).last;
          final entry = report.latestEntries.single;
          expect(entry.execution, 'Complete');
          expect(
            entry.candidates.any((candidate) => candidate.date == '2022-06-17'),
            isTrue,
          );
          expect(entry.outcome, 'ReviewNeeded');
          final comic = (await findComicByIdFrb(comicId: comicId))!;
          expect(comic.publishedAt, isNull);
          expect(comic.locks.publishedAt, isFalse);
          await record({
            'status': 'PASSED',
            'prepared_pid': preparation!['pid'],
            'availability': availability,
            'provenance': provenance,
            'model_bytes': OcrModelStore.totalBytes,
            'task_id': report.id,
            'outcome': entry.outcome,
            'candidate_dates': [
              for (final candidate in entry.candidates) candidate.date,
            ],
            'date': comic.publishedAt,
            'date_locked': comic.locks.publishedAt,
            'raw_report': jsonDecode(
              await publicationDateReportFrb(taskId: report.id),
            ),
            'limitation': 'Dart HTTP creation denied; host must independently record actual OS network isolation',
          });
          // ignore: avoid_print
          print('OCR_OFFLINE_RESTART_PASSED');
        } on Object catch (error, stack) {
          await record({
            'status': 'FAILED',
            'error': error.toString(),
            'stack': stack.toString(),
          });
          rethrow;
        } finally {
          HttpOverrides.global = previous;
          await gateway.dispose();
        }
      });
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

class _RejectHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('Offline restart verification forbids network setup');
}
