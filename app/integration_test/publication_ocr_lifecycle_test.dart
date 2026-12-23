import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:hentai_library/src/rust/frb_generated.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';

/// Opt-in actual OS callback acceptance. The host must background and foreground
/// the running app after OCR_LIFECYCLE_BACKGROUND_READY. No lifecycle state is
/// synthesized here; missing host actions fail with a timeout.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('OCR_OS_LIFECYCLE');
  testWidgets(
    'real OCR survives OS background then cancels and retries explicitly',
    (tester) async {
      expect(Platform.isAndroid || Platform.isIOS, isTrue);
      final lifecycle = _ObservedLifecycle();
      WidgetsBinding.instance.addObserver(lifecycle);
      final engine = _ObservedEngine();
      engine.onFirstRequest = () => lifecycle.armed = true;
      final gateway = FrbPublicationRecognitionGateway(engine);
      addTearDown(() async {
        WidgetsBinding.instance.removeObserver(lifecycle);
        if (!engine.release.isCompleted) engine.release.complete();
        await gateway.dispose();
      });
      // Keep a real rendered Flutter surface while the host operates the app.
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: Text('OCR OS lifecycle acceptance')),
        ),
      );
      await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp(
          'eromi-ocr-os-lifecycle-',
        );
        final resources = await Directory('${root.path}/resources').create();
        final book = await Directory('${resources.path}/first-edition')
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
        final bytes = img.encodePng(image);
        for (final name in ['001', '002']) {
          await File('${book.path}/$name.png').writeAsBytes(bytes);
        }
        await RustLib.init();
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
        if (const String.fromEnvironment('OCR_MODEL_ROOT').isEmpty) {
          await gateway.prepare();
        }
        expect(await gateway.ready(), isTrue);
        final task = await gateway.start(
          libraryId: library.libraryId,
          comicIds: [comicId],
          trailingPages: 2,
          requireConfirmation: true,
        );
        final originalRun = gateway.run(task).toList();
        await engine.entered.future.timeout(const Duration(minutes: 2));
        await lifecycle.backgrounded.future.timeout(const Duration(minutes: 2));
        await lifecycle.foregrounded.future.timeout(const Duration(minutes: 2));
        // Backgrounding itself must not cancel/restart the persisted task. Hold
        // the first real OCR response at the transport boundary until explicit
        // cancellation, so fast devices cannot finish before host adb actions.
        expect((await gateway.refresh(task.id)).state, 'Running');
        await gateway.cancel(task.id);
        engine.release.complete();
        await originalRun.timeout(const Duration(minutes: 2));
        final cancelled = await gateway.refresh(task.id);
        expect(cancelled.state, 'Cancelled');
        expect(cancelled.latestEntries.single.outcome, 'Unfinished');
        expect(
          engine.requests,
          1,
          reason: 'Cancelled task must not read its second Page',
        );
        final retried = await gateway.retry(task.id, [comicId]);
        expect(retried.state, 'Pending');
        expect(
          engine.requests,
          1,
          reason: 'Retry remains explicit until run is called',
        );
        final result = await gateway.run(retried).last;
        expect(result.latestEntries.single.execution, 'Complete');
        expect(
          result.latestEntries.single.candidates.any(
            (c) => c.date == '2022-06-17',
          ),
          isTrue,
        );
        expect(result.latestEntries.single.outcome, 'ReviewNeeded');
        expect(engine.requests, 3);
        final reopened = await gateway.refresh(task.id);
        expect(reopened.latestEntries.single.attempt, 2);
        expect(
          reopened.latestEntries.single.candidates.any(
            (c) => c.date == '2022-06-17',
          ),
          isTrue,
        );
        final comic = (await findComicByIdFrb(comicId: comicId))!;
        expect(comic.publishedAt, isNull);
        expect(comic.locks.publishedAt, isFalse);
        // ignore: avoid_print
        print(
          'OCR_LIFECYCLE_COMPLETE ${jsonEncode({'states': lifecycle.states, 'requests': engine.requests, 'outcome': reopened.latestEntries.single.outcome})}',
        );
      });
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}

class _ObservedLifecycle with WidgetsBindingObserver {
  bool armed = false;
  final backgrounded = Completer<void>();
  final foregrounded = Completer<void>();
  final states = <String>[];
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!armed) return;
    states.add(state.name);
    if (state == AppLifecycleState.paused && !backgrounded.isCompleted) {
      backgrounded.complete();
    }
    if (state == AppLifecycleState.resumed &&
        backgrounded.isCompleted &&
        !foregrounded.isCompleted) {
      foregrounded.complete();
    }
  }
}

class _ObservedEngine extends OfflineOcrEngine {
  _ObservedEngine()
    : super(
        modelRoot: const String.fromEnvironment('OCR_MODEL_ROOT').isEmpty
            ? null
            : Directory(const String.fromEnvironment('OCR_MODEL_ROOT')),
      );
  final entered = Completer<void>();
  final release = Completer<void>();
  int requests = 0;
  void Function()? onFirstRequest;
  @override
  Future<String> recognize(String requestJson, Uint8List imageBytes) async {
    requests++;
    final inference = super.recognize(requestJson, imageBytes);
    if (!entered.isCompleted) {
      onFirstRequest?.call();
      entered.complete();
      // ignore: avoid_print
      print('OCR_LIFECYCLE_BACKGROUND_READY');
      await release.future;
    }
    return inference;
  }
}
