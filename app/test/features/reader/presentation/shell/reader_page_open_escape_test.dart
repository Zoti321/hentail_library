import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/reader/application/manage_read_session_use_case.dart';
import 'package:hentai_library/features/reader/application/open_read_session_use_case.dart';
import 'package:hentai_library/features/reader/application/read_session_page_load_exception.dart';
import 'package:hentai_library/features/reader/domain/comic_page_source_port.dart';
import 'package:hentai_library/features/reader/domain/image_set_navigation.dart';
import 'package:hentai_library/features/reader/domain/image_set_read_port.dart';
import 'package:hentai_library/features/reader/domain/native_reader_port.dart';
import 'package:hentai_library/features/reader/domain/opened_read_session.dart';
import 'package:hentai_library/features/reader/domain/read_session_capabilities.dart';
import 'package:hentai_library/features/reader/domain/read_session_page.dart';
import 'package:hentai_library/features/reader/domain/read_session_source.dart';
import 'package:hentai_library/features/reader/domain/read_session_subject.dart';
import 'package:hentai_library/features/reader/domain/reader_comic_ref.dart';
import 'package:hentai_library/features/reader/domain/reader_page_payload.dart';
import 'package:hentai_library/features/reader/presentation/image/reader_image_cache.dart';
import 'package:hentai_library/features/reader/presentation/providers/reader_dependencies.dart';
import 'package:hentai_library/features/reader/presentation/providers/session_providers.dart';
import 'package:hentai_library/features/reader/presentation/shell/reader_open_error_panel.dart';
import 'package:hentai_library/features/reader/presentation/shell/reader_shell_page.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_providers.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_zoom_continuous_item.dart';
import 'package:hentai_library/features/reading_history/public.dart';
import 'package:hentai_library/features/reading_stats/public.dart';
import 'package:hentai_library/shared/application/contracts/comic_read_query.dart';
import 'package:hentai_library/shared/presentation/providers/comic_read_query_provider.dart';
import 'package:hentai_library/shared/ui/navigation/app_root_navigator_key.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/fakes/settings_test_fakes.dart';
import '../../../../support/pump_localized_app.dart';

const ImageSetReadSessionSource _source = ImageSetReadSessionSource(
  libraryId: 'img-1',
  imageSetId: 'a',
  startIndex: 0,
);

class _StubComicLookup implements ComicReadQuery {
  @override
  Future<ComicReadSnapshot?> findById(String comicId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubPageSource implements ComicPageSourcePort {
  @override
  Future<List<ReadSessionPage>> loadPages(ReaderComicRef comic) async =>
      const <ReadSessionPage>[];

  @override
  Future<Uint8List?> loadPageBytes({
    required String comicId,
    required int pageIndex,
  }) async => null;

  @override
  Future<ReaderPagePayload> loadReaderPage({
    required String comicId,
    required int pageIndex,
  }) async => ReaderPageBytes(Uint8List(0));

  @override
  Future<void> prefetchPages({
    required String comicId,
    required List<int> pageIndexes,
    required int generation,
  }) async {}

  @override
  Future<void> clearPageCache({required String comicId}) async {}
}

class _StubNative implements NativeReaderPort {
  @override
  Future<void> openComic(ReaderComicRef comic) async {}

  @override
  Future<void> closeComic(String comicId) async {}

  @override
  Future<void> clear() async {}
}

class _StubImageSetReadPort implements ImageSetReadPort {
  @override
  Future<ImageSetOpenedReadSession> openSession({
    required String libraryId,
    required String imageSetId,
    required int startIndex,
    String? artworkId,
  }) async {
    throw StateError('unused');
  }

  @override
  Future<Uint8List> loadPageBytes(ImageSetReadPage page) async => Uint8List(0);

  @override
  Future<List<ImageSetNavItem>> listNavigableImageSets({
    required String libraryId,
  }) async => const <ImageSetNavItem>[];
}

List<Override> _baseOverrides({
  required Future<OpenedReadSession> Function() open,
}) {
  final OpenReadSessionUseCase openUseCase = OpenReadSessionUseCase(
    comicLookup: _StubComicLookup(),
    pageSource: _StubPageSource(),
    readResumePage: (_) async => null,
    sessionPort: _StubNative(),
    imageSetReadPort: _StubImageSetReadPort(),
  );
  return <Override>[
    libraryRevisionStateProvider.overrideWithValue(
      const LibraryRevisionState(),
    ),
    imageSetReadPortProvider.overrideWithValue(_StubImageSetReadPort()),
    comicReadQueryProvider.overrideWithValue(_StubComicLookup()),
    comicPageSourcePortProvider.overrideWithValue(_StubPageSource()),
    nativeReaderPortProvider.overrideWithValue(_StubNative()),
    readResumePageQueryProvider.overrideWithValue((_) async => null),
    recordReadingProgressCommandProvider.overrideWithValue(
      ({
        required String comicId,
        required String title,
        required DateTime lastReadTime,
        required int pageIndex,
      }) async {},
    ),
    recordReadSessionActivityCommandProvider.overrideWithValue(
      ({
        required String comicId,
        required bool incognito,
        required Duration foregroundElapsed,
        required int pageIndex,
        required int pageCount,
      }) async {},
    ),
    openReadSessionUseCaseProvider.overrideWithValue(openUseCase),
    manageReadSessionUseCaseProvider.overrideWithValue(
      ManageReadSessionUseCase(
        openReadSession: openUseCase,
        recordProgress: ({
          required String comicId,
          required String title,
          required DateTime lastReadTime,
          required int pageIndex,
        }) async {},
        recordActivity: ({
          required String comicId,
          required bool incognito,
          required Duration foregroundElapsed,
          required int pageIndex,
          required int pageCount,
        }) async {},
      ),
    ),
    readerSessionOpenFromSourceProvider(
      source: _source,
      incognito: false,
      startFromFirstPage: true,
    ).overrideWith((Ref ref) => open()),
  ];
}

Future<void> _pumpFrames(WidgetTester tester, {int frames = 24}) async {
  for (int i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _pumpReaderHost(
  WidgetTester tester, {
  required List<Override> overrides,
  Locale locale = const Locale('zh'),
}) async {
  final config = localizedTestAppConfig(locale: locale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        navigatorKey: appRootNavigatorKey,
        locale: config.locale,
        localizationsDelegates: config.delegates,
        supportedLocales: config.locales,
        theme: buildAppTheme(Brightness.light),
        home: Builder(
          builder: (BuildContext context) {
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const ReaderPage.forSource(source: _source),
                    ),
                  );
                },
                child: const Text('open-reader'),
              ),
            );
          },
        ),
      ),
    ),
  );
  await _pumpFrames(tester);
  await tester.tap(find.text('open-reader'));
  await _pumpFrames(tester);
}

Future<void> _openStrip(
  WidgetTester tester, {
  int count = 1,
  String zoomMode = 'fitWidth',
  String mode = 'webtoon',
  int resume = 1,
  Locale locale = const Locale('zh'),
  Size size = const Size(900, 600),
  ReaderPageImageData Function(int)? imageAt,
  List<Override> overrides = const [],
}) async {
  configureTestView(tester, size);
  await _pumpReaderHost(
    tester,
    locale: locale,
    overrides: <Override>[
      ..._baseOverrides(
        open: () async => OpenedReadSession(
          subject: ReadSessionSubject(
            sessionKey: _source.sessionKey,
            title: 'Strip',
            pageCount: count,
          ),
          source: _source,
          capabilities: ReadSessionCapabilities.from(_source),
          pages: List.generate(
            count,
            (int i) => ReadSessionDirPage(filePath: '', pageIndex: i),
          ),
          resumePageIndex: resume,
        ),
      ),
      appSettingRepositoryProvider.overrideWithValue(
        MemoryAppSettingRepository(
          initial: AppSetting(
            readingModeId: mode,
            zoomModeId: zoomMode,
            autoPlayModeId: 'seriesLoop',
            readerAutoPlayIntervalSeconds: 1,
            autoScrollSecondsPerScreen: 4,
          ),
        ),
      ),
      comicImagesProvider(comicId: _source.sessionKey).overrideWith(
        (ref) async => List.generate(
          count,
          imageAt ?? (int i) => ReaderDirPageImageData(File(''), pageIndex: i),
        ),
      ),
      ...overrides,
    ],
  );
  if (mode == 'webtoon') {
    expect(find.byType(ReaderZoomContinuousItem), findsWidgets);
  }
}

Future<void> _space(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.space);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('missing archive page stops retrying and retries in place', (
    tester,
  ) async {
    int loads = 0;
    Completer<ReaderPagePayload>? retry;
    await _openStrip(
      tester,
      count: 12,
      resume: 12,
      zoomMode: 'fitScreen',
      imageAt: (i) =>
          ReaderArchivePageImageData(comicId: _source.sessionKey, pageIndex: i),
      overrides: [
        sessionReaderPageProvider(
          sessionKey: _source.sessionKey,
          pageIndex: 11,
        ).overrideWith((ref) async {
          loads++;
          return retry?.future ?? const ReaderPageFilePath('missing-12');
        }),
      ],
    );
    await _pumpFrames(tester, frames: 40);
    expect(find.text('第 12 页加载失败'), findsOneWidget);
    expect(loads, 9);
    final item = find.byType(ReaderZoomContinuousItem).last;
    final rect = tester.getRect(item);
    final button = find.text('重试此页').hitTestable();
    retry = Completer<ReaderPagePayload>();
    await tester.tap(button);
    await _pumpFrames(tester);
    expect(loads, 10);
    expect(button, findsNothing);
    expect(find.bySemanticsLabel('返回上一页'), findsNothing);
    expect(tester.getRect(item), rect);
    retry.completeError(StateError('still unavailable'));
    await _pumpFrames(tester);
    expect(button, findsOneWidget);
    expect(loads, 10);
    retry = Completer<ReaderPagePayload>();
    await tester.tap(button);
    await _pumpFrames(tester);
    expect(loads, 11);
    await tester.binding.handlePopRoute();
    await _pumpFrames(tester);
    expect(loads, 11);
    expect(find.byType(ReaderPage), findsNothing);
    final previous = retry;
    retry = Completer<ReaderPagePayload>();
    await tester.tap(find.text('open-reader'));
    await _pumpFrames(tester);
    expect(loads, 12);
    previous.complete(ReaderPageBytes(Uint8List(0)));
    await _pumpFrames(tester);
    expect(button, findsNothing);
    expect(find.bySemanticsLabel('正在加载第 12 页'), findsOneWidget);
    retry.complete(ReaderPageBytes(Uint8List(0)));
    await _pumpFrames(tester);
    expect(button, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a failed spread page retries without turning or losing its peer',
    (tester) async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      // Decode the real PNG outside the widget test's fake clock.
      await tester.runAsync(() async {
        final stream = ReaderPageDecodeImageProvider(memoryBytes: bytes)
            .resolve(ImageConfiguration.empty);
        final decoded = Completer<void>();
        final listener = ImageStreamListener((info, _) {
          info.dispose();
          decoded.complete();
        }, onError: decoded.completeError);
        stream.addListener(listener);
        await decoded.future;
        stream.removeListener(listener);
      });
      addTearDown(clearReaderImageCache);
      final retry = Completer<ReaderPagePayload>();
      final loads = [0, 0];
      await _openStrip(
        tester,
        count: 4,
        mode: 'dualPage',
        zoomMode: 'fitScreen',
        imageAt: (i) => ReaderArchivePageImageData(
          comicId: _source.sessionKey,
          pageIndex: i,
        ),
        overrides: [
          for (int i = 0; i < 4; i++)
            sessionReaderPageProvider(
              sessionKey: _source.sessionKey,
              pageIndex: i,
            ).overrideWith((ref) async {
              if (i < 2) loads[i]++;
              if (i == 1) {
                if (loads[i] <= 9) throw const FormatException('unavailable');
                return retry.future;
              }
              return ReaderPageBytes(bytes);
            }),
        ],
      );
      await _pumpFrames(tester, frames: 40);
      expect(find.text('第 2 页加载失败'), findsOneWidget);
      expect(find.bySemanticsLabel('正在加载第 1 页'), findsNothing);
      expect(loads, [1, 9]);
      await tester.tap(find.text('重试此页'));
      await _pumpFrames(tester);
      expect(find.bySemanticsLabel('正在加载第 2 页'), findsOneWidget);
      expect(find.bySemanticsLabel('返回上一页'), findsNothing);
      expect(loads, [1, 10]);
      retry.complete(ReaderPageBytes(bytes));
      await _pumpFrames(tester);
      expect(find.text('重试此页'), findsNothing);
      expect(find.bySemanticsLabel('正在加载第 2 页'), findsNothing);
      expect(
        tester.widget<ReaderLayout>(find.byType(ReaderLayout)).currentPage,
        1,
      );
      expect(loads, [1, 10]);
    },
  );

  testWidgets('compact keyboard retry lets the reader leave the failed page', (
    tester,
  ) async {
    final pending = Completer<ReaderPagePayload>();
    int loads = 0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openStrip(
      tester,
      mode: 'paged',
      count: 2,
      size: const Size(390, 844),
      locale: const Locale('en'),
      zoomMode: 'fitScreen',
      imageAt: (i) =>
          ReaderArchivePageImageData(comicId: _source.sessionKey, pageIndex: i),
      overrides: [
        sessionReaderPageProvider(
          sessionKey: _source.sessionKey,
          pageIndex: 0,
        ).overrideWith((ref) async {
          loads++;
          if (loads == 1) return ReaderPageBytes(Uint8List(0));
          return pending.future;
        }),
      ],
    );
    expect(find.bySemanticsLabel('Page 1 failed to load'), findsOneWidget);
    expect(find.text('Retry this page').hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _pumpFrames(tester);
    expect(loads, 2);
    expect(find.bySemanticsLabel('Loading page 1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _pumpFrames(tester);
    pending.completeError(StateError('too late'));
    await _pumpFrames(tester);
    expect(
      tester.widget<ReaderLayout>(find.byType(ReaderLayout)).currentPage,
      2,
    );
    expect(find.text('Page 1 failed to load').hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a single image that fits the viewport stays still and stops', (
    tester,
  ) async {
    await _openStrip(tester, zoomMode: 'fitScreen');
    final image = find.byType(ReaderZoomContinuousItem);
    final Rect initial = tester.getRect(image);
    await _space(tester);
    await _pumpFrames(tester);
    expect(
      tester.widget<ReaderLayout>(find.byType(ReaderLayout)).autoPlayEnabled,
      isFalse,
    );
    await tester.pump(const Duration(seconds: 5));
    expect(tester.getRect(image), initial);
  });

  testWidgets('resizing updates the pace and leaving discards playback', (
    tester,
  ) async {
    await _openStrip(tester);
    final image = find.byType(ReaderZoomContinuousItem);
    await _space(tester);
    await tester.pump(const Duration(milliseconds: 500));
    tester.view.physicalSize = const Size(900, 500);
    await tester.pump();
    final double top = tester.getTopLeft(image).dy;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(image).dy, closeTo(top - 125, 1));
    await tester.tapAt(const Offset(450, 250));
    await _pumpFrames(tester);
    await tester.tap(find.bySemanticsLabel('返回上一页'));
    await _pumpFrames(tester);
    expect(find.byType(ReaderPage), findsNothing);
    await tester.tap(find.text('open-reader'));
    await _pumpFrames(tester);
    expect(
      tester.widget<ReaderLayout>(find.byType(ReaderLayout)).autoPlayEnabled,
      isFalse,
    );
    final double reopened = tester.getTopLeft(image).dy;
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(image).dy, reopened);
  });

  testWidgets(
    'auto-scroll tracks visible pages and stops on manual navigation',
    (tester) async {
      await _openStrip(tester, count: 3);
      await _space(tester);
      await tester.pump(const Duration(seconds: 9));
      await tester.pump();
      await tester.pump();
      ReaderLayout layout() =>
          tester.widget<ReaderLayout>(find.byType(ReaderLayout));
      expect(layout().currentPage, 2);
      expect(layout().autoPlayEnabled, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _pumpFrames(tester);
      expect(layout().currentPage, 3);
      expect(layout().autoPlayEnabled, isFalse);
      await _space(tester);
      await tester.pump(const Duration(seconds: 5));
      await _pumpFrames(tester);
      expect(layout().autoPlayEnabled, isFalse);
      expect(layout().currentPage, 3);
    },
  );

  testWidgets(
    'drag, wheel, and app background interrupt until explicitly restarted',
    (tester) async {
      await _openStrip(tester);
      final image = find.byType(ReaderZoomContinuousItem);
      Future<void> expectPaused() async {
        await _pumpFrames(tester);
        final double top = tester.getTopLeft(image).dy;
        await tester.pump(const Duration(seconds: 1));
        expect(tester.getTopLeft(image).dy, top);
        expect(
          tester
              .widget<ReaderLayout>(find.byType(ReaderLayout))
              .autoPlayEnabled,
          isFalse,
        );
      }

      await _space(tester);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.dragFrom(const Offset(450, 300), const Offset(0, -80));
      await expectPaused();
      await _space(tester);
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: Offset(450, 300),
          scrollDelta: Offset(0, 50),
        ),
      );
      await expectPaused();
      await _space(tester);
      final double beforeBackground = tester.getTopLeft(image).dy;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 20));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await expectPaused();
      expect(tester.getTopLeft(image).dy, beforeBackground);
    },
  );

  testWidgets(
    'opening settings stops playback and switching layouts keeps it off',
    (tester) async {
      await _openStrip(tester, count: 2);
      await _space(tester);
      await tester.tapAt(const Offset(450, 300));
      await _pumpFrames(tester);
      await tester.tap(find.bySemanticsLabel('阅读设置'));
      await _pumpFrames(tester);
      expect(find.text('4 秒/屏'), findsOneWidget);
      expect(
        tester.widget<ReaderLayout>(find.byType(ReaderLayout)).autoPlayEnabled,
        isFalse,
      );
      await tester.tap(find.text('翻页').first);
      await _pumpFrames(tester);
      expect(find.text('1 秒'), findsOneWidget);
      expect(
        tester.widget<ReaderLayout>(find.byType(ReaderLayout)).autoPlayEnabled,
        isFalse,
      );
      await tester.tap(find.text('条漫').first);
      await _pumpFrames(tester);
      expect(find.text('4 秒/屏'), findsOneWidget);
      expect(
        tester.widget<ReaderLayout>(find.byType(ReaderLayout)).autoPlayEnabled,
        isFalse,
      );
    },
  );

  testWidgets('reduced motion stops auto-scroll and disallows restarting', (
    tester,
  ) async {
    await _openStrip(tester);
    await _space(tester);
    await tester.pump(const Duration(milliseconds: 250));
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await _pumpFrames(tester);
    final image = find.byType(ReaderZoomContinuousItem);
    final double top = tester.getTopLeft(image).dy;
    await _space(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(image).dy, top);
    expect(
      tester.widget<ReaderLayout>(find.byType(ReaderLayout)).autoPlayEnabled,
      isFalse,
    );
  });
  testWidgets(
    'Space scrolls inside a single tall image and stops at its bottom',
    (tester) async {
      await _openStrip(tester);
      final image = find.byType(ReaderZoomContinuousItem);
      final double start = tester.getTopLeft(image).dy;
      await _space(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(image).dy, closeTo(start - 150, 1));
      await tester.tapAt(const Offset(450, 300));
      await _pumpFrames(tester);
      expect(find.bySemanticsLabel('暂停自动滚动'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('暂停自动滚动'));
      await tester.pump();
      final double paused = tester.getTopLeft(image).dy;
      await tester.pump(const Duration(seconds: 2));
      expect(tester.getTopLeft(image).dy, paused);
      await tester.tap(find.bySemanticsLabel('开始自动滚动'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      await _pumpFrames(tester);
      expect(tester.getBottomLeft(image).dy, closeTo(600, 1));
      expect(find.bySemanticsLabel('开始自动滚动'), findsOneWidget);
    },
  );

  testWidgets(
    'loading shell shows chrome back and exits without waiting open',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 800));
      final Completer<OpenedReadSession> hang = Completer<OpenedReadSession>();
      await _pumpReaderHost(
        tester,
        overrides: _baseOverrides(open: () => hang.future),
      );

      expect(find.byType(ReaderPage), findsOneWidget);
      expect(find.byType(ReaderLayout), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsWidgets);

      await tester.tap(find.bySemanticsLabel('返回上一页'));
      await _pumpFrames(tester);

      expect(find.byType(ReaderPage), findsNothing);
      expect(find.text('open-reader'), findsOneWidget);
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('open error shows chrome and panel back exits', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 800));
    await _pumpReaderHost(
      tester,
      overrides: _baseOverrides(
        open: () async {
          throw ReadSessionPageLoadException.loadFailed(
            comicId: _source.sessionKey,
            path: _source.sessionKey,
            cause: StateError('open failed'),
          );
        },
      ),
    );

    expect(find.byType(ReaderOpenErrorPanel), findsOneWidget);
    expect(find.byType(ReaderLayout), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('返回上一页'));
    await _pumpFrames(tester);

    expect(find.byType(ReaderPage), findsNothing);
    expect(find.text('open-reader'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('open error panel back-to-detail exits', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 800));
    await _pumpReaderHost(
      tester,
      overrides: _baseOverrides(
        open: () async {
          throw ReadSessionPageLoadException.loadFailed(
            comicId: _source.sessionKey,
            path: _source.sessionKey,
            cause: StateError('open failed'),
          );
        },
      ),
    );

    expect(find.byType(ReaderOpenErrorPanel), findsOneWidget);
    await tester.tap(find.text('返回详情'));
    await _pumpFrames(tester);

    expect(find.byType(ReaderPage), findsNothing);
    expect(find.text('open-reader'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });
}
