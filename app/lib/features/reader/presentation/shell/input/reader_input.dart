import 'package:flutter/services.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/presentation/shell/input/reader_tap_zone.dart';

/// Maps a horizontal tap to the classic reader thirds.
///
/// [direction] 为 RTL 时左右区对调（左=下一页，右=上一页）。
ReaderTapZone resolveReaderTapZone({
  required double globalX,
  required double width,
  PageReadingDirection direction = PageReadingDirection.leftToRight,
}) {
  if (width <= 0) {
    return ReaderTapZone.center;
  }
  final bool rtl = direction == PageReadingDirection.rightToLeft;
  if (globalX < width * 0.3) {
    return rtl ? ReaderTapZone.right : ReaderTapZone.left;
  }
  if (globalX > width * 0.7) {
    return rtl ? ReaderTapZone.left : ReaderTapZone.right;
  }
  return ReaderTapZone.center;
}

enum ReaderKeyboardCommand {
  prevPage,
  nextPage,
  toggleAutoPlay,
  hideControls,
  exit,
}

/// [direction] 为 RTL 时左右方向键对调。
ReaderKeyboardCommand? readerKeyboardCommandFor(
  LogicalKeyboardKey key, {
  required bool showControls,
  PageReadingDirection direction = PageReadingDirection.leftToRight,
}) {
  final bool rtl = direction == PageReadingDirection.rightToLeft;
  if (key == LogicalKeyboardKey.arrowLeft) {
    return rtl
        ? ReaderKeyboardCommand.nextPage
        : ReaderKeyboardCommand.prevPage;
  }
  if (key == LogicalKeyboardKey.arrowRight) {
    return rtl
        ? ReaderKeyboardCommand.prevPage
        : ReaderKeyboardCommand.nextPage;
  }
  if (key == LogicalKeyboardKey.space) {
    return ReaderKeyboardCommand.toggleAutoPlay;
  }
  if (key == LogicalKeyboardKey.escape) {
    return showControls
        ? ReaderKeyboardCommand.hideControls
        : ReaderKeyboardCommand.exit;
  }
  return null;
}
