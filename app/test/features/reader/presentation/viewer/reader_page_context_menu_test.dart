import 'dart:async';

import 'package:eromi/features/reader/application/copy_page_image_use_case.dart';
import 'package:eromi/shared/domain/clipboard_image_port.dart';
import 'package:eromi/features/reader/domain/read_session_capabilities.dart';
import 'package:eromi/features/reader/domain/read_session_source.dart';
import 'package:eromi/features/reader/domain/read_session_subject.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/features/reader/domain/reader_page_payload.dart';
import 'package:eromi/features/reader/domain/reading_mode.dart';
import 'package:eromi/features/reader/domain/reading_preferences.dart';
import 'package:eromi/features/reader/presentation/providers/page_image_copy_providers.dart';
import 'package:eromi/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:eromi/features/reader/presentation/routing/reader_route_context.dart';
import 'package:eromi/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:eromi/features/reader/presentation/view_models/read_session_providers.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_page_aspect_ratios.dart';
import 'package:eromi/features/reader/presentation/view_models/series_reader_provider.dart';
import 'package:eromi/features/reader/presentation/viewer/reader_content.dart';
import 'package:eromi/features/reader/presentation/viewer/widgets/reader_page_tile.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/cover_command_providers.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

const _comic = ReaderComicRef(
  comicId: 'comic-1',
  path: '/comic-1.cbz',
  resourceType: ResourceType.cbz,
  pageCount: 10,
  title: 'Comic',
);

class _Reader extends ReaderViewModel {
  _Reader(this.initial);
  final ReaderUiState initial;

  @override
  Future<ReaderUiState> build(ReaderViewModelKey key) async => initial;

  @override
  void setIndex(int value) {
    state = AsyncData(state.requireValue.copyWith(currentIndex: value));
  }

  void replaceSession() {
    state = AsyncData(
      initial.copyWith(
        subject: ReadSessionSubject(
          sessionKey: initial.sessionKey,
          title: 'Replacement',
          pageCount: 10,
        ),
      ),
    );
  }
}

class _Clipboard implements ClipboardImagePort {
  final writes = <Uint8List>[];
  Object? error;

  @override
  Future<void> writePng(Uint8List pngBytes) async {
    if (error != null) throw error!;
    writes.add(pngBytes);
  }
}

class _Host {
  _Host({
    this.seriesId = ' series-1 ',
    this.incognito = false,
    this.source = const ComicReadSessionSource('comic-1'),
    this.mode = ReadingMode.dualPage,
    this.rtl = false,
    this.current = 7,
  });

  String? seriesId;
  final bool incognito;
  final ReadSessionSource source;
  final ReadingMode mode;
  final bool rtl;
  final int current;
  final covers = <({String kind, String id, int page})>[];
  final copies = <({String sessionKey, int archivePageIndex})>[];
  final clipboard = _Clipboard();
  Completer<Uint8List?>? pendingCopy;
  late _Reader reader;
  late ProviderContainer container;

  ReaderViewModelKey get key =>
      readerViewModelKeyForSource(source, incognito: incognito);

  Future<void> pump(WidgetTester tester) async {
    configureTestView(tester, const Size(1000, 700));
    reader = _Reader(
      ReaderUiState(
        subject: ReadSessionSubject(
          sessionKey: source.sessionKey,
          title: 'Comic',
          pageCount: 10,
        ),
        comic: source is ComicReadSessionSource ? _comic : null,
        capabilities: ReadSessionCapabilities.from(
          source,
          incognito: incognito,
        ),
        readingMode: mode,
        currentIndex: current,
        totalPagesOverride: 10,
      ),
    );
    final overrides = <Override>[
      readerViewModelProvider(key).overrideWith(() => reader),
      readingPreferencesProvider.overrideWithValue(
        const ReadingPreferences.defaults().copyWith(
          readingMode: mode,
          zoomMode: ReaderZoomMode.fitScreen,
          pageReadingDirection: rtl
              ? PageReadingDirection.rightToLeft
              : PageReadingDirection.leftToRight,
        ),
      ),
      comicImagesProvider(comicId: source.sessionKey).overrideWith(
        (ref) async => [
          for (int i = 0; i < 10; i++)
            ReaderArchivePageImageData(
              comicId: source.sessionKey,
              pageIndex: i,
            ),
        ],
      ),
      for (int i = 0; i < 10; i++)
        sessionReaderPageProvider(
          sessionKey: source.sessionKey,
          pageIndex: i,
        ).overrideWith((ref) async => ReaderPageBytes(Uint8List(0))),
      readSessionContextForReaderProvider(
        comicId: source.sessionKey,
        incognito: incognito,
        seriesNavigation: source is ComicReadSessionSource,
      ).overrideWith(
        (ref) async => ReadSessionContextData(
          seriesId: seriesId,
          navContext: const ReaderNavContextData(
            items: [],
            currentIndex: -1,
            pendingJumpPageOneBased: null,
          ),
          pendingJumpPageOneBased: null,
        ),
      ),
      setComicCoverFromPageCommandProvider.overrideWithValue(
        ({
          required String comicId,
          required String path,
          required ResourceType resourceType,
          required int pageIndex,
        }) async => covers.add((kind: 'comic', id: comicId, page: pageIndex)),
      ),
      setSeriesCoverFromPageCommandProvider.overrideWithValue(
        ({
          required String seriesId,
          required String comicId,
          required String path,
          required ResourceType resourceType,
          required int pageIndex,
        }) async => covers.add((kind: 'series', id: seriesId, page: pageIndex)),
      ),
      copyPageImageUseCaseProvider.overrideWithValue(
        CopyPageImageUseCase(
          loadPageBytes:
              ({
                required String sessionKey,
                required int archivePageIndex,
              }) async {
                copies.add((
                  sessionKey: sessionKey,
                  archivePageIndex: archivePageIndex,
                ));
                return pendingCopy?.future ?? Uint8List.fromList([1, 2, 3]);
              },
          clipboardImage: clipboard,
          encodePng: (bytes) async => bytes,
        ),
      ),
    ];
    container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    if (mode == ReadingMode.webtoon) {
      for (int i = 0; i < 10; i++) {
        container
            .read(readerPageAspectRatiosProvider.notifier)
            .remember(
              comicId: source.sessionKey,
              pageIndexZeroBased: i,
              width: 1000,
              height: 280,
            );
      }
    }
    // ReaderPage owns these active providers in production.
    container.listen(readerViewModelProvider(key), (_, _) {});
    container.listen(
      readSessionContextForReaderProvider(
        comicId: source.sessionKey,
        incognito: incognito,
        seriesNavigation: source is ComicReadSessionSource,
      ),
      (_, _) {},
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: buildLocalizedTestMaterialApp(
          home: Scaffold(
            body: ReaderContent(
              viewKey: key,
              comicId: source.sessionKey,
              incognito: incognito,
              initialPage: current - 1,
              readingMode: mode,
            ),
          ),
        ),
      ),
    );
    await _Host.frames(tester);
  }

  Future<void> open(WidgetTester tester, int page, {bool touch = false}) async {
    final tile = find
        .byWidgetPredicate(
          (widget) =>
              widget is ReaderPageTile &&
              widget.imageData.archivePageIndex == page,
        )
        .hitTestable();
    expect(tile, findsOneWidget);
    if (touch) {
      await tester.longPress(tile);
    } else {
      await tester.tap(
        tile,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
    }
    await _Host.frames(tester);
  }

  static Future<void> frames(WidgetTester tester) async {
    for (int i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }
}

void main() {
  testWidgets(
    'continuous noncurrent page is copied without moving reading position',
    (tester) async {
      final host = _Host(mode: ReadingMode.webtoon, current: 8);
      await host.pump(tester);
      expect(
        host.container
            .read(readerViewModelProvider(host.key))
            .requireValue
            .currentIndex,
        8,
      );
      await host.open(tester, 8);
      await tester.tap(find.text('复制图片'));
      await _Host.frames(tester);
      expect(host.copies, [(sessionKey: 'comic-1', archivePageIndex: 8)]);
      expect(host.clipboard.writes.single, Uint8List.fromList([1, 2, 3]));
      expect(
        host.container
            .read(readerViewModelProvider(host.key))
            .requireValue
            .currentIndex,
        8,
      );
    },
  );

  testWidgets('leaving Reader during copy cancels its clipboard write', (
    tester,
  ) async {
    final host = _Host();
    await host.pump(tester);
    host.pendingCopy = Completer<Uint8List?>();
    await host.open(tester, 7);
    await tester.tap(find.text('复制图片'));
    await _Host.frames(tester);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: host.container,
        child: buildLocalizedTestMaterialApp(
          home: const Scaffold(body: Text('exited')),
        ),
      ),
    );
    await _Host.frames(tester);
    host.pendingCopy!.complete(Uint8List.fromList([8, 9]));
    await _Host.frames(tester);
    expect(host.clipboard.writes, isEmpty);
    expect(find.text('exited'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final unsupported in [false, true]) {
    testWidgets('copy failure has localized feedback ($unsupported)', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(tester);
      host.clipboard.error = unsupported
          ? const ImageClipboardUnsupported()
          : StateError('clipboard');
      await host.open(tester, 7);
      await tester.tap(find.text('复制图片'));
      await _Host.frames(tester);
      expect(
        find.text(unsupported ? '当前平台不支持图片剪贴板' : '无法复制图片，请重试'),
        findsOneWidget,
      );
      expect(host.clipboard.writes, isEmpty);
    });
  }

  testWidgets(
    'scrolling, swiping and pinch zoom do not execute page commands',
    (tester) async {
      final host = _Host(mode: ReadingMode.webtoon, current: 8);
      await host.pump(tester);
      await tester.dragFrom(const Offset(500, 400), const Offset(0, -150));
      await _Host.frames(tester);
      final first = await tester.startGesture(
        const Offset(400, 350),
        pointer: 10,
      );
      final second = await tester.startGesture(
        const Offset(600, 350),
        pointer: 11,
      );
      await first.moveBy(const Offset(-50, 0));
      await second.moveBy(const Offset(50, 0));
      await first.up();
      await second.up();
      await _Host.frames(tester);
      expect(find.text('复制图片'), findsNothing);
      expect(host.covers, isEmpty);
      expect(host.clipboard.writes, isEmpty);
    },
  );

  testWidgets(
    'right-clicked spread page has ordered cover actions and uses its zero-based index',
    (tester) async {
      final host = _Host();
      await host.pump(tester);
      await host.open(tester, 7);
      expect(find.text('复制图片'), findsOneWidget);
      expect(find.text('将此页设为漫画封面'), findsOneWidget);
      expect(find.text('将此页设为系列封面'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('复制图片')).dy,
        lessThan(tester.getTopLeft(find.text('将此页设为漫画封面')).dy),
      );
      expect(
        tester.getTopLeft(find.text('将此页设为漫画封面')).dy,
        lessThan(tester.getTopLeft(find.text('将此页设为系列封面')).dy),
      );
      await tester.tap(find.text('将此页设为漫画封面'));
      await _Host.frames(tester);
      expect(host.covers, [(kind: 'comic', id: 'comic-1', page: 7)]);
      expect(
        host.container
            .read(readerViewModelProvider(host.key))
            .requireValue
            .currentIndex,
        7,
      );
      expect(find.text('已设为漫画封面'), findsOneWidget);
    },
  );

  for (final touch in [false, true]) {
    testWidgets(
      'series action uses the hit page in an incognito RTL spread ($touch)',
      (tester) async {
        final host = _Host(incognito: true, rtl: true);
        await host.pump(tester);
        await host.open(tester, 6, touch: touch);
        expect(host.covers, isEmpty);
        expect(host.clipboard.writes, isEmpty);
        expect(find.text('复制图片'), findsOneWidget);
        await tester.tap(find.text('将此页设为系列封面'));
        await _Host.frames(tester);
        expect(host.covers, [(kind: 'series', id: 'series-1', page: 6)]);
        expect(
          host.container
              .read(readerViewModelProvider(host.key))
              .requireValue
              .currentIndex,
          7,
        );
        expect(find.text('已设为系列封面'), findsOneWidget);
      },
    );
  }

  for (final series in <String?>[null, '   ']) {
    testWidgets('standalone Comic hides series cover action ($series)', (
      tester,
    ) async {
      final host = _Host(seriesId: series);
      await host.pump(tester);
      await host.open(tester, 7, touch: true);
      expect(find.text('复制图片'), findsOneWidget);
      expect(find.text('将此页设为漫画封面'), findsOneWidget);
      expect(find.text('将此页设为系列封面'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _Host.frames(tester);
      expect(host.covers, isEmpty);
      expect(host.clipboard.writes, isEmpty);
      expect(
        host.container
            .read(readerViewModelProvider(host.key))
            .requireValue
            .currentIndex,
        7,
      );
    });
  }

  for (final artwork in <String?>[null, 'artwork-1']) {
    testWidgets('Image set / Artwork only copy the selected image ($artwork)', (
      tester,
    ) async {
      final host = _Host(
        source: ImageSetReadSessionSource(
          libraryId: 'lib',
          imageSetId: 'set',
          startIndex: 0,
          artworkId: artwork,
        ),
      );
      await host.pump(tester);
      await host.open(tester, 7, touch: artwork != null);
      expect(find.text('将此页设为漫画封面'), findsNothing);
      expect(find.text('将此页设为系列封面'), findsNothing);
      expect(host.copies, isEmpty);
      await tester.tap(find.text('复制图片'));
      await _Host.frames(tester);
      expect(host.copies, [
        (sessionKey: host.source.sessionKey, archivePageIndex: 7),
      ]);
      expect(host.clipboard.writes, hasLength(1));
      expect(host.covers, isEmpty);
    });
  }

  testWidgets('page turn after menu opening preserves the captured page', (
    tester,
  ) async {
    final host = _Host();
    await host.pump(tester);
    await host.open(tester, 7);
    host.reader.setIndex(1);
    await _Host.frames(tester);
    await tester.tap(find.text('将此页设为漫画封面'));
    await _Host.frames(tester);
    expect(host.covers, [(kind: 'comic', id: 'comic-1', page: 7)]);
    expect(
      host.container
          .read(readerViewModelProvider(host.key))
          .requireValue
          .currentIndex,
      1,
    );
  });

  testWidgets(
    'a replacement session cannot receive a stale page cover command',
    (tester) async {
      final host = _Host();
      await host.pump(tester);
      await host.open(tester, 7);
      host.reader.replaceSession();
      await _Host.frames(tester);
      await tester.tap(find.text('将此页设为漫画封面'));
      await _Host.frames(tester);
      expect(host.covers, isEmpty);
    },
  );

  testWidgets(
    'series membership replacement cancels the selected series write',
    (tester) async {
      final host = _Host();
      await host.pump(tester);
      await host.open(tester, 7);
      host.seriesId = 'other-series';
      host.container.invalidate(
        readSessionContextForReaderProvider(comicId: host.source.sessionKey),
      );
      await _Host.frames(tester);
      await tester.tap(find.text('将此页设为系列封面'));
      await _Host.frames(tester);
      expect(host.covers, isEmpty);
    },
  );

  testWidgets(
    'replacing the session during copy does not overwrite the clipboard',
    (tester) async {
      final host = _Host();
      await host.pump(tester);
      host.pendingCopy = Completer<Uint8List?>();
      await host.open(tester, 7);
      await tester.tap(find.text('复制图片'));
      await _Host.frames(tester);
      host.reader.replaceSession();
      host.pendingCopy!.complete(Uint8List.fromList([8, 9]));
      await _Host.frames(tester);
      expect(host.clipboard.writes, isEmpty);
      expect(host.copies, [(sessionKey: 'comic-1', archivePageIndex: 7)]);
    },
  );

  for (final current in [1, 10]) {
    testWidgets(
      'single-page boundary uses original zero-based index ($current)',
      (tester) async {
        final host = _Host(mode: ReadingMode.paged, current: current);
        await host.pump(tester);
        await host.open(tester, current - 1);
        await tester.tap(find.text('将此页设为漫画封面'));
        await _Host.frames(tester);
        expect(host.covers, [
          (kind: 'comic', id: 'comic-1', page: current - 1),
        ]);
      },
    );
  }
}
