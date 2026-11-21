import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/presentation/shell/input/reader_tap_zone.dart';
import 'package:hentai_library/features/reader/presentation/shell/input/reader_input.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_zoom_layout.dart';

void main() {
  group('resolveReaderTapZone', () {
    test('LTR keeps left=prev side mapping', () {
      expect(
        resolveReaderTapZone(globalX: 10, width: 100),
        ReaderTapZone.left,
      );
      expect(
        resolveReaderTapZone(globalX: 90, width: 100),
        ReaderTapZone.right,
      );
    });

    test('RTL swaps left/right zones', () {
      expect(
        resolveReaderTapZone(
          globalX: 10,
          width: 100,
          direction: PageReadingDirection.rightToLeft,
        ),
        ReaderTapZone.right,
      );
      expect(
        resolveReaderTapZone(
          globalX: 90,
          width: 100,
          direction: PageReadingDirection.rightToLeft,
        ),
        ReaderTapZone.left,
      );
    });
  });

  group('readerKeyboardCommandFor', () {
    test('RTL swaps arrow keys', () {
      expect(
        readerKeyboardCommandFor(
          LogicalKeyboardKey.arrowLeft,
          showControls: true,
          direction: PageReadingDirection.rightToLeft,
        ),
        ReaderKeyboardCommand.nextPage,
      );
      expect(
        readerKeyboardCommandFor(
          LogicalKeyboardKey.arrowRight,
          showControls: true,
          direction: PageReadingDirection.rightToLeft,
        ),
        ReaderKeyboardCommand.prevPage,
      );
    });
  });

  group('readerZoomBoxFit', () {
    test('maps each mode', () {
      expect(readerZoomBoxFit(ReaderZoomMode.fitScreen), BoxFit.contain);
      expect(readerZoomBoxFit(ReaderZoomMode.fitWidth), BoxFit.fitWidth);
      expect(readerZoomBoxFit(ReaderZoomMode.fitHeight), BoxFit.fitHeight);
      expect(readerZoomBoxFit(ReaderZoomMode.smartFill), BoxFit.cover);
      expect(readerZoomBoxFit(ReaderZoomMode.originalSize), BoxFit.none);
    });
  });
}
