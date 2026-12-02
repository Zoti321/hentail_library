import 'dart:io';
import 'dart:typed_data';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/shared/ui/models/comic_cover_source.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/app_comic_image.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/card_letterboxed_cover_image.dart';

import '../../../../support/pump_localized_app.dart';

/// Feedback loop for Ashtray Artwork covers staying surfaceContainerHighest gray.
///
/// Header cover uses [Image.memory] and paints; Artwork tiles use
/// [CardLetterboxedCoverImage] → [ExtendedImage.memory]. This asserts the tile
/// path actually paints [RawImage] for a persisted preview JPEG from the
/// reproducing Image set.
void main() {
  late Uint8List jpeg;

  setUpAll(() {
    final File file = File('../tmp_debug/ashtray_cover.jpg');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'export Ashtray cover thumb to tmp_debug/ashtray_cover.jpg',
    );
    jpeg = file.readAsBytesSync();
    expect(jpeg.length, greaterThan(1000));
    expect(jpeg[0], 0xFF);
    expect(jpeg[1], 0xD8);
  });

  Future<bool> _paintsPixels(WidgetTester tester, Finder root) async {
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final bool hasFlutterRaw = find
          .descendant(of: root, matching: find.byType(RawImage))
          .evaluate()
          .isNotEmpty;
      final bool hasExtendedRaw = find
          .descendant(of: root, matching: find.byType(ExtendedRawImage))
          .evaluate()
          .isNotEmpty;
      if (hasFlutterRaw || hasExtendedRaw) {
        return true;
      }
    }
    return false;
  }

  testWidgets('Image.memory paints Ashtray preview jpeg', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: Scaffold(
        body: SizedBox(
          key: const Key('imageMemoryRoot'),
          width: 120,
          height: 180,
          child: Image.memory(jpeg, fit: BoxFit.cover, gaplessPlayback: true),
        ),
      ),
    );
    await tester.pump();
    expect(
      await _paintsPixels(tester, find.byKey(const Key('imageMemoryRoot'))),
      isTrue,
    );
  });

  testWidgets('CardLetterboxedCoverImage paints Ashtray preview jpeg', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: Scaffold(
        body: SizedBox(
          key: const Key('letterboxRoot'),
          width: 120,
          height: 180,
          child: CardLetterboxedCoverImage(
            cover: ComicCoverSource.bytes(jpeg),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(ExtendedImage), findsOneWidget);
    expect(find.byType(AppComicImage), findsOneWidget);

    final bool painted = await _paintsPixels(
      tester,
      find.byKey(const Key('letterboxRoot')),
    );
    if (!painted) {
      debugDumpApp();
    }
    expect(
      painted,
      isTrue,
      reason:
          'Artwork tile path must paint pixels; gray letterbox = user symptom',
    );
  });
}
