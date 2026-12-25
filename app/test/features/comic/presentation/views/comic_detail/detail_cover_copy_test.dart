import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:eromi/features/comic/presentation/providers/comic_cover_providers.dart';
import 'package:eromi/features/comic/presentation/views/comic_detail/comic_detail_cover.dart';
import 'package:eromi/shared/domain/clipboard_image_port.dart';
import 'package:eromi/infrastructure/platform/page_image_png_encoder.dart';
import 'package:eromi/features/comic/presentation/widgets/series_slot_builders.dart';
import 'package:eromi/features/series/presentation/providers/series_cover_providers.dart';
import 'package:eromi/features/series/presentation/views/series_detail/series_detail_cover.dart';
import 'package:eromi/shared/domain/thumbnail/series_cover_source.dart';
import 'package:eromi/shared/presentation/providers/image_clipboard_providers.dart';
import 'package:eromi/shared/presentation/providers/series_slot_providers.dart';
import 'package:eromi/shared/ui/models/comic_cover_source.dart';
import 'package:eromi/shared/ui/models/comic_cover_state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../../../../support/fakes/comic_cover_test_fakes.dart';
import '../../../../../support/pump_localized_app.dart';

class _Clipboard implements ClipboardImagePort {
  final List<Uint8List> writes = <Uint8List>[];
  final attempt = Completer<void>();
  Object? failure;

  @override
  Future<void> writePng(Uint8List pngBytes) async {
    if (!attempt.isCompleted) attempt.complete();
    final error = failure;
    if (error != null) throw error;
    writes.add(pngBytes);
  }
}

class _MutableCover extends FixedComicCover {
  _MutableCover(super.initial);
  int retries = 0;

  void replace(ComicCoverState next) => state = next;

  @override
  void retryLoad() {
    retries++;
    state = ComicCoverReady(ComicCoverSource.bytes(_coverBytes()));
  }
}

Uint8List _coverBytes({int red = 180}) {
  final image = img.Image(width: 12, height: 18);
  img.fill(image, color: img.ColorRgb8(red, 40, 70));
  return img.encodePng(image);
}

Future<void> _settleImages(WidgetTester tester) async {
  await tester.pump();
  final stopwatch = Stopwatch()..start();
  while (PaintingBinding.instance.imageCache.pendingImageCount > 0) {
    if (stopwatch.elapsed > const Duration(seconds: 10)) {
      throw StateError('Cover decoding did not complete');
    }
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _finishCopy(WidgetTester tester, _Clipboard clipboard) async {
  final stopwatch = Stopwatch()..start();
  while (!clipboard.attempt.isCompleted) {
    if (stopwatch.elapsed > const Duration(seconds: 10)) {
      throw StateError('Image copy did not complete');
    }
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    });
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('comic detail right click copies the displayed full image once', (
    tester,
  ) async {
    final clipboard = _Clipboard();
    final bytes = _coverBytes();
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: Center(
          child: SizedBox(width: 160, child: ComicDetailCover(comicId: 'c1')),
        ),
      ),
      overrides: [
        comicCoverProvider('c1').overrideWith(
          () => FixedComicCover(ComicCoverReady(ComicCoverSource.bytes(bytes))),
        ),
        clipboardImagePortProvider.overrideWithValue(clipboard),
        imagePngEncoderProvider.overrideWithValue(encodePageImagePng),
      ],
    );
    await _settleImages(tester);
    await tester.tap(
      find.byType(ComicDetailCover),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('复制图片'), findsOneWidget);
    expect(clipboard.writes, isEmpty);
    await tester.tap(find.text('复制图片'));
    await _finishCopy(tester, clipboard);
    expect(clipboard.writes, hasLength(1));
    final copied = img.decodePng(clipboard.writes.single)!;
    expect(copied.width, 12);
    expect(copied.height, 18);
    expect(copied.getPixel(0, 0).r, 180);
    expect(find.text('图片已复制'), findsOneWidget);
  });

  for (final fallback in <bool>[false, true]) {
    for (final longPress in <bool>[false, true]) {
      testWidgets(
        'series ${fallback ? 'member fallback' : 'custom'} cover ${longPress ? 'long press' : 'right click'} copies its displayed image',
        (tester) async {
          final clipboard = _Clipboard();
          final bytes = _coverBytes(red: fallback ? 60 : 220);
          await pumpLocalizedApp(
            tester,
            locale: const Locale('en'),
            home: const Scaffold(
              body: Center(
                child: SizedBox(
                  width: 160,
                  child: SeriesDetailCover(seriesId: 's1'),
                ),
              ),
            ),
            overrides: [
              seriesCoverSourceProvider('s1').overrideWith(
                (ref) async => fallback
                    ? const SeriesCoverFallbackComic('member-2')
                    : SeriesCoverCustomThumbnail(bytes),
              ),
              seriesCoverSlotProvider.overrideWithValue(buildSeriesCoverSlot),
              comicCoverProvider('member-2').overrideWith(
                () => FixedComicCover(
                  ComicCoverReady(ComicCoverSource.bytes(bytes)),
                ),
              ),
              clipboardImagePortProvider.overrideWithValue(clipboard),
              imagePngEncoderProvider.overrideWithValue(encodePageImagePng),
            ],
          );
          await _settleImages(tester);
          await _settleImages(tester);
          if (longPress) {
            await tester.longPress(find.byType(SeriesDetailCover));
          } else {
            await tester.tap(
              find.byType(SeriesDetailCover),
              buttons: kSecondaryMouseButton,
            );
          }
          await tester.pumpAndSettle();
          expect(find.text('Copy image'), findsOneWidget);
          expect(clipboard.writes, isEmpty);
          await tester.tap(find.text('Copy image'));
          await _finishCopy(tester, clipboard);
          expect(clipboard.writes, hasLength(1));
          final copied = img.decodePng(clipboard.writes.single)!;
          expect(copied.width, 12);
          expect(copied.height, 18);
          expect(copied.getPixel(0, 0).r, fallback ? 60 : 220);
        },
      );
    }
  }

  testWidgets(
    'cancel, target replacement and later copy preserve target image',
    (tester) async {
      final clipboard = _Clipboard();
      final cover = _MutableCover(
        ComicCoverReady(ComicCoverSource.bytes(_coverBytes())),
      );
      await pumpLocalizedApp(
        tester,
        home: const Scaffold(
          body: Center(
            child: SizedBox(width: 160, child: ComicDetailCover(comicId: 'c1')),
          ),
        ),
        overrides: [
          comicCoverProvider('c1').overrideWith(() => cover),
          clipboardImagePortProvider.overrideWithValue(clipboard),
          imagePngEncoderProvider.overrideWithValue(encodePageImagePng),
        ],
      );
      await _settleImages(tester);
      await tester.longPress(find.byType(ComicDetailCover));
      await tester.pumpAndSettle();
      expect(clipboard.writes, isEmpty);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(clipboard.writes, isEmpty);
      await tester.longPress(find.byType(ComicDetailCover));
      await tester.pumpAndSettle();
      cover.replace(
        ComicCoverReady(ComicCoverSource.bytes(_coverBytes(red: 99))),
      );
      await _settleImages(tester);
      await tester.tap(find.text('复制图片'));
      await tester.pumpAndSettle();
      expect(clipboard.writes, isEmpty);
      await tester.longPress(find.byType(ComicDetailCover));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制图片'));
      await _finishCopy(tester, clipboard);
      expect(clipboard.writes, hasLength(1));
      expect(img.decodePng(clipboard.writes.single)!.getPixel(0, 0).r, 99);
    },
  );

  for (final state in <ComicCoverState>[
    const ComicCoverLoading(),
    const ComicCoverNoCover(),
    const ComicCoverError(),
    ComicCoverReady(ComicCoverSource.bytes(Uint8List.fromList([1, 2, 3]))),
  ]) {
    testWidgets('${state.runtimeType} never offers an executable image copy', (
      tester,
    ) async {
      await pumpLocalizedApp(
        tester,
        home: const Scaffold(
          body: SizedBox(width: 160, child: ComicDetailCover(comicId: 'c1')),
        ),
        overrides: [
          comicCoverProvider('c1').overrideWith(() => FixedComicCover(state)),
        ],
      );
      await _settleImages(tester);
      await tester.longPress(find.byType(ComicDetailCover));
      await tester.pumpAndSettle();
      expect(find.text('复制图片'), findsNothing);
    });
  }

  testWidgets('detail retry remains a tap and enables copy after recovery', (
    tester,
  ) async {
    final cover = _MutableCover(const ComicCoverError());
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SizedBox(width: 160, child: ComicDetailCover(comicId: 'c1')),
      ),
      overrides: [comicCoverProvider('c1').overrideWith(() => cover)],
    );
    await tester.tap(find.byType(ComicDetailCover));
    await _settleImages(tester);
    expect(cover.retries, 1);
    await tester.longPress(find.byType(ComicDetailCover));
    await tester.pumpAndSettle();
    expect(find.text('复制图片'), findsOneWidget);
    expect(cover.retries, 1);
    await tester.tapAt(const Offset(790, 590));
    await tester.pumpAndSettle();
  });

  for (final unsupported in <bool>[false, true]) {
    testWidgets(
      'copy ${unsupported ? 'unsupported platform' : 'failure'} is localized',
      (tester) async {
        final clipboard = _Clipboard()
          ..failure = unsupported
              ? const ImageClipboardUnsupported()
              : StateError('do not expose plugin internals');
        await pumpLocalizedApp(
          tester,
          locale: const Locale('en'),
          home: const Scaffold(
            body: SizedBox(width: 160, child: ComicDetailCover(comicId: 'c1')),
          ),
          overrides: [
            comicCoverProvider('c1').overrideWith(
              () => FixedComicCover(
                ComicCoverReady(ComicCoverSource.bytes(_coverBytes())),
              ),
            ),
            clipboardImagePortProvider.overrideWithValue(clipboard),
            imagePngEncoderProvider.overrideWithValue(encodePageImagePng),
          ],
        );
        await _settleImages(tester);
        await tester.longPress(find.byType(ComicDetailCover));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy image'));
        await _finishCopy(tester, clipboard);
        expect(clipboard.writes, isEmpty);
        expect(
          find.text(
            unsupported
                ? 'Image clipboard is not supported on this platform'
                : 'Could not copy image. Please try again.',
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'series refresh disables stale copy and copies the new fallback',
    (tester) async {
      final clipboard = _Clipboard();
      Completer<SeriesCoverSource>? refresh;
      await pumpLocalizedApp(
        tester,
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 160,
              child: SeriesDetailCover(seriesId: 's1'),
            ),
          ),
        ),
        overrides: [
          seriesCoverSourceProvider('s1').overrideWith(
            (ref) =>
                refresh?.future ??
                Future.value(SeriesCoverCustomThumbnail(_coverBytes(red: 10))),
          ),
          seriesCoverSlotProvider.overrideWithValue(buildSeriesCoverSlot),
          comicCoverProvider('member-2').overrideWith(
            () => FixedComicCover(
              ComicCoverReady(ComicCoverSource.bytes(_coverBytes(red: 75))),
            ),
          ),
          clipboardImagePortProvider.overrideWithValue(clipboard),
          imagePngEncoderProvider.overrideWithValue(encodePageImagePng),
        ],
      );
      await _settleImages(tester);
      await _settleImages(tester);
      await tester.longPress(find.byType(SeriesDetailCover));
      await tester.pumpAndSettle();
      refresh = Completer<SeriesCoverSource>();
      ProviderScope.containerOf(
        tester.element(find.byType(SeriesDetailCover)),
        listen: false,
      ).invalidate(seriesCoverSourceProvider('s1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制图片'));
      await tester.pumpAndSettle();
      expect(clipboard.writes, isEmpty);
      await tester.longPress(find.byType(SeriesDetailCover));
      await tester.pumpAndSettle();
      expect(find.text('复制图片'), findsNothing);
      refresh.complete(const SeriesCoverFallbackComic('member-2'));
      await _settleImages(tester);
      await _settleImages(tester);
      await tester.longPress(find.byType(SeriesDetailCover));
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制图片'));
      await _finishCopy(tester, clipboard);
      expect(clipboard.writes, hasLength(1));
      expect(img.decodePng(clipboard.writes.single)!.getPixel(0, 0).r, 75);
    },
  );

  testWidgets('reloading the same file path invalidates an already open menu', (
    tester,
  ) async {
    final file = (await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp(
        'eromi_cover_copy_',
      );
      return File('${directory.path}/cover.png').writeAsBytes(_coverBytes());
    }))!;
    addTearDown(() async {
      // One explicitly named fixture file; leave the temporary directory intact.
      await file.delete();
    });
    final clipboard = _Clipboard();
    final cover = _MutableCover(
      ComicCoverReady(ComicCoverSource.file(file.path)),
    );
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SizedBox(width: 160, child: ComicDetailCover(comicId: 'c1')),
      ),
      overrides: [
        comicCoverProvider('c1').overrideWith(() => cover),
        clipboardImagePortProvider.overrideWithValue(clipboard),
        imagePngEncoderProvider.overrideWithValue(encodePageImagePng),
      ],
    );
    await _settleImages(tester);
    await tester.longPress(find.byType(ComicDetailCover));
    await tester.pumpAndSettle();
    await tester.runAsync(() => file.writeAsBytes(_coverBytes(red: 25)));
    cover.replace(ComicCoverReady(ComicCoverSource.file(file.path)));
    await _settleImages(tester);
    await tester.tap(find.text('复制图片'));
    await tester.pumpAndSettle();
    expect(clipboard.writes, isEmpty);
    expect(clipboard.attempt.isCompleted, isFalse);
  });

  testWidgets('leaving a detail cover while encoding prevents a stale write', (
    tester,
  ) async {
    final clipboard = _Clipboard();
    final encoded = Completer<Uint8List>();
    final showCover = ValueNotifier<bool>(true);
    addTearDown(showCover.dispose);
    await pumpLocalizedApp(
      tester,
      home: Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: showCover,
          builder: (context, visible, child) => visible
              ? const SizedBox(
                  width: 160,
                  child: ComicDetailCover(comicId: 'c1'),
                )
              : const Text('Another page'),
        ),
      ),
      overrides: [
        comicCoverProvider('c1').overrideWith(
          () => FixedComicCover(
            ComicCoverReady(ComicCoverSource.bytes(_coverBytes())),
          ),
        ),
        clipboardImagePortProvider.overrideWithValue(clipboard),
        imagePngEncoderProvider.overrideWithValue((bytes) => encoded.future),
      ],
    );
    await _settleImages(tester);
    await tester.longPress(find.byType(ComicDetailCover));
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制图片'));
    await tester.pumpAndSettle();
    showCover.value = false;
    await tester.pump();
    encoded.complete(_coverBytes());
    await tester.pumpAndSettle();
    expect(find.text('Another page'), findsOneWidget);
    expect(clipboard.writes, isEmpty);
  });
}
