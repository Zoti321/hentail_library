import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:image/image.dart' as img;

import 'frb_wire_harness.dart';

/// Synthetic external OCR boundary; these tests exercise real native task and
/// report persistence, not model inference or mobile OS lifecycle acceptance.
class _PendingOcrEngine extends OfflineOcrEngine {
  final requested = Completer<void>();
  final release = Completer<void>();
  int requests = 0;
  int disposals = 0;

  @override
  Future<String> availabilityJson() async => jsonEncode({
    'Ready': {
      'backend': 'lifecycle-test-transport',
      'backend_version': '1',
      'model': null,
      'model_version': null,
      'model_sha256': null,
    },
  });

  @override
  Future<String> recognize(String requestJson, Uint8List bytes) async {
    requests++;
    if (!requested.isCompleted) requested.complete();
    await release.future;
    // Deliberately return a late transport failure instead of cooperatively
    // ending recognize() from cancel(). Disposal releases this held response;
    // native cancellation must ignore it after the task is cancelled.
    return jsonEncode({
      'Failed': {
        'identity': jsonDecode(requestJson),
        'detail': 'late response',
      },
    });
  }

  @override
  void cancel() {}

  @override
  Future<void> dispose() async {
    disposals++;
    if (!release.isCompleted) release.complete();
  }
}

void main() {
  test(
    'disposing a running gateway cancels native task and ignores late OCR',
    () async {
      await initRustLibForWireTest();
      final root = await Directory.systemTemp.createTemp(
        'ocr-gateway-lifecycle-',
      );
      final resources = await Directory('${root.path}/resources').create();
      final book = await Directory('${resources.path}/book').create();
      final image = img.encodePng(img.Image(width: 64, height: 64));
      for (final page in ['001', '002']) {
        await File('${book.path}/$page.png').writeAsBytes(image);
      }
      initDbFrb(appDataDir: root.path, dbFileName: 'lifecycle');
      final library = createLocalLibraryFrb(rootPath: resources.path);
      await syncLibraryFrb(
        handle: createSyncHandleFrb(),
        scanMode: SyncScanModeDto.full,
        syncAll: false,
        targetLibraryId: library.libraryId,
        credentials: [],
      ).drain<void>();
      final comicId = comicIdFromPathFrb(rawPath: book.path);
      final engine = _PendingOcrEngine();
      var notifications = 0;
      final gateway = FrbPublicationRecognitionGateway(
        engine,
        onApplied: (_) => notifications++,
      );
      addTearDown(gateway.dispose);
      final task = await gateway.start(
        libraryId: library.libraryId,
        comicIds: [comicId],
        trailingPages: 2,
        requireConfirmation: false,
      );
      final streamDone = gateway.run(task).toList();
      await engine.requested.future.timeout(const Duration(seconds: 20));
      expect((await gateway.refresh(task.id)).state, 'Running');
      await gateway.dispose().timeout(const Duration(seconds: 10));
      await streamDone.timeout(const Duration(seconds: 10));
      await gateway.dispose();
      expect(engine.disposals, 1);
      expect(
        engine.requests,
        1,
        reason: 'No inference on the second Page after disposal',
      );
      final saved = await gateway.refresh(task.id);
      expect(saved.state, 'Cancelled');
      expect(saved.latestEntries.single.outcome, 'Unfinished');
      expect(
        saved.latestEntries.single.errors,
        isEmpty,
        reason: 'Late external failure must not replace the cancelled attempt',
      );
      expect(notifications, 0);
      final comic = (await findComicByIdFrb(comicId: comicId))!;
      expect(comic.publishedAt, isNull);
      expect(comic.locks.publishedAt, isFalse);
      await expectLater(gateway.run(task).toList(), throwsStateError);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
