/// Horizontal tap region for classic reader page-turn zones (production).
enum ReaderTapZone { left, center, right }

/// Lab / layout chrome tap zones (MD3 immersive: ~20% edges, ~60% center).
enum ReaderViewportTapZone { left, center, right }

const double _kReaderEdgeTapFraction = 0.2;

ReaderViewportTapZone resolveReaderViewportTapZone({
  required double localX,
  required double width,
}) {
  if (width <= 0) {
    return ReaderViewportTapZone.center;
  }
  if (localX < width * _kReaderEdgeTapFraction) {
    return ReaderViewportTapZone.left;
  }
  if (localX > width * (1 - _kReaderEdgeTapFraction)) {
    return ReaderViewportTapZone.right;
  }
  return ReaderViewportTapZone.center;
}
