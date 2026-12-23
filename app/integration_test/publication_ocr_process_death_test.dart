import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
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

/// Actual same-install process loss. The host kills the first launch only after
/// its durable READY_TO_KILL marker, creates verify-recovery, then relaunches.
/// The test never edits task state to simulate recovery.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('OCR_PROCESS_DEATH');
  testWidgets(
    'mobile process death preserves writes and requires explicit retry',
    (tester) async {
      await tester.runAsync(() async {
        final support = await getApplicationSupportDirectory();
        final root = await Directory(
          p.join(support.path, 'ocr-process-death-acceptance'),
        ).create(recursive: true);
        final marker = File(p.join(root.path, 'running.json'));
        final output = File(p.join(root.path, 'result.json'));
        final verification = await File(p.join(root.path, 'verify-recovery'))
            .exists();
        final engine = _CrashBoundaryEngine();
        final gateway = FrbPublicationRecognitionGateway(engine);
        Future<Map<String, dynamic>> raw(String task) async =>
            jsonDecode(await publicationDateReportFrb(taskId: task))
                as Map<String, dynamic>;
        Future<void> record(Map<String, Object?> data) => output.writeAsString(
          '${const JsonEncoder.withIndent('  ').convert({'pid': pid, 'phase': verification ? 'verify' : 'prepare', ...data})}\n',
          flush: true,
        );
        // ignore: avoid_print
        print('OCR_PROCESS_DEATH_ARTIFACTS ${root.path}');
        try {
          if (!verification && await marker.exists()) {
            throw StateError(
              'Existing running marker; refusing to replace crash evidence',
            );
          }
          if (!verification) await gateway.prepare();
          expect(await gateway.ready(), isTrue);
          final availability = jsonDecode(await engine.availabilityJson());
          await RustLib.init();
          initDbFrb(appDataDir: root.path, dbFileName: 'isolated');
          if (!verification) {
            final resources = await Directory(p.join(root.path, 'resources'))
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
            for (final name in ['completed', 'unfinished']) {
              final book = await Directory(p.join(resources.path, name))
                  .create();
              await File(p.join(book.path, '001.png'))
                  .writeAsBytes(img.encodePng(image));
            }
            final library = createLocalLibraryFrb(rootPath: resources.path);
            await syncLibraryFrb(
              handle: createSyncHandleFrb(),
              scanMode: SyncScanModeDto.full,
              syncAll: false,
              targetLibraryId: library.libraryId,
              credentials: [],
            ).drain<void>();
            final completedId = comicIdFromPathFrb(
              rawPath: p.join(resources.path, 'completed'),
            );
            final unfinishedId = comicIdFromPathFrb(
              rawPath: p.join(resources.path, 'unfinished'),
            );
            final completed = await gateway.start(
              libraryId: library.libraryId,
              comicIds: [completedId],
              trailingPages: 1,
              requireConfirmation: false,
            );
            final saved = await gateway.run(completed).last;
            expect(saved.latestEntries.single.outcome, 'Applied');
            final comic = (await findComicByIdFrb(comicId: completedId))!;
            expect(
              comic.publishedAt,
              DateTime.utc(2022, 6, 17).millisecondsSinceEpoch,
            );
            expect(comic.locks.publishedAt, isTrue);
            final pending = await gateway.start(
              libraryId: library.libraryId,
              comicIds: [unfinishedId],
              trailingPages: 1,
              requireConfirmation: true,
            );
            engine.holdNext = true;
            final running = gateway.run(pending).toList();
            await engine.held.future.timeout(const Duration(minutes: 2));
            final runningReport = await raw(pending.id);
            expect(runningReport['state'], 'Running');
            await marker.writeAsString(
              jsonEncode({
                'pid': pid,
                'completed_task': completed.id,
                'pending_task': pending.id,
                'completed_id': completedId,
                'unfinished_id': unfinishedId,
                'completed_report': await raw(completed.id),
                'pending_report': runningReport,
                'availability': availability,
              }),
              flush: true,
            );
            await record({'status': 'READY_TO_KILL'});
            // ignore: avoid_print
            print('OCR_PROCESS_DEATH_READY_TO_KILL');
            await running; // Host force-stop must terminate this outstanding task.
            fail(
              'Host must kill first process before its OCR request completes',
            );
          } else {
            final before =
                jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
            expect(before['pid'], isNot(pid));
            expect(availability, before['availability']);
            // Production DB initialization recovers abandoned Running tasks.
            final reports = await gateway.reports();
            expect(reports, hasLength(2));
            final completedTask = before['completed_task'] as String;
            final pendingTask = before['pending_task'] as String;
            final completedId = before['completed_id'] as String;
            final unfinishedId = before['unfinished_id'] as String;
            expect(await raw(completedTask), before['completed_report']);
            final interrupted = await raw(pendingTask);
            expect(interrupted['state'], 'Interrupted');
            expect(
              interrupted['entries'],
              (before['pending_report'] as Map)['entries'],
            );
            final interruptedReport = await gateway.refresh(pendingTask);
            await gateway.run(interruptedReport).drain<void>();
            expect(
              engine.requests,
              0,
              reason: 'Interrupted tasks do not resume implicitly',
            );
            expect(await raw(pendingTask), interrupted);
            final completedComic = (await findComicByIdFrb(
              comicId: completedId,
            ))!;
            expect(
              completedComic.publishedAt,
              DateTime.utc(2022, 6, 17).millisecondsSinceEpoch,
            );
            expect(completedComic.locks.publishedAt, isTrue);
            final unchanged = (await findComicByIdFrb(comicId: unfinishedId))!;
            expect(unchanged.publishedAt, isNull);
            expect(unchanged.locks.publishedAt, isFalse);
            final retry = await gateway.retry(pendingTask, [unfinishedId]);
            expect(retry.state, 'Pending');
            expect(engine.requests, 0);
            final retried = await gateway.run(retry).last;
            expect(engine.requests, 1);
            expect(retried.latestEntries.single.attempt, 2);
            expect(retried.latestEntries.single.execution, 'Complete');
            expect(retried.latestEntries.single.outcome, 'ReviewNeeded');
            expect(
              retried.latestEntries.single.candidates.any(
                (c) => c.date == '2022-06-17',
              ),
              isTrue,
            );
            final finalReport = await raw(pendingTask);
            expect(
              (finalReport['entries'] as List).first,
              (interrupted['entries'] as List).first,
            );
            expect(await raw(completedTask), before['completed_report']);
            expect(
              (await findComicByIdFrb(comicId: unfinishedId))!.publishedAt,
              isNull,
            );
            expect(
              (await findComicByIdFrb(comicId: unfinishedId))!
                  .locks
                  .publishedAt,
              isFalse,
            );
            await record({
              'status': 'PASSED',
              'previous_pid': before['pid'],
              'availability': availability,
              'completed_report': await raw(completedTask),
              'interrupted_report': interrupted,
              'retried_report': finalReport,
              'requests_after_restart': engine.requests,
            });
            // ignore: avoid_print
            print('OCR_PROCESS_DEATH_PASSED');
          }
        } on Object catch (error, stack) {
          await record({
            'status': 'FAILED',
            'error': '$error',
            'stack': '$stack',
          });
          rethrow;
        } finally {
          await gateway.dispose();
        }
      });
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

class _CrashBoundaryEngine extends OfflineOcrEngine {
  bool holdNext = false;
  int requests = 0;
  final held = Completer<void>();
  @override
  Future<String> recognize(String requestJson, Uint8List imageBytes) async {
    requests++;
    if (holdNext) {
      held.complete();
      await Completer<void>().future;
    }
    return super.recognize(requestJson, imageBytes);
  }
}
