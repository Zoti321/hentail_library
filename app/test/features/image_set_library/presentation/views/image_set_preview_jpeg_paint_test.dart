import 'dart:typed_data';

import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:hentai_library/shared/ui/models/comic_cover_source.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/app_comic_image.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/card_letterboxed_cover_image.dart';

import '../../../../support/pump_localized_app.dart';

void main() {
  late Uint8List jpeg;

  setUpAll(() {
    final source = img.Image(width: 120, height: 180);
    img.fill(source, color: img.ColorRgb8(220, 80, 40));
    jpeg = Uint8List.fromList(img.encodeJpg(source, quality: 90));
    expect(jpeg[0], 0xFF);
    expect(jpeg[1], 0xD8);
  });

  Future<bool> paintsPixels(WidgetTester tester, Finder root) async {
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

  testWidgets('Image.memory paints generated preview jpeg', (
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
      await paintsPixels(tester, find.byKey(const Key('imageMemoryRoot'))),
      isTrue,
    );
  });

  testWidgets('CardLetterboxedCoverImage paints generated preview jpeg', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: Scaffold(
        body: SizedBox(
          key: const Key('letterboxRoot'),
          width: 120,
          height: 180,
          child: CardLetterboxedCoverImage(cover: ComicCoverSource.bytes(jpeg)),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(ExtendedImage), findsOneWidget);
    expect(find.byType(AppComicImage), findsOneWidget);

    final bool painted = await paintsPixels(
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
