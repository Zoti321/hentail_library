import 'package:flutter/material.dart';

/// Shell layout metrics for the desktop content card.
abstract final class DesktopShellMetrics {
  static const double paneCornerRadius = 20;

  /// Logical px the content card paints under the rail trailing edge.
  ///
  /// Covers the intermittent hairline where [ClipRRect] anti-aliasing meets a
  /// fractional rail width (spring expand/collapse or subpixel layout).
  static const double contentRailSeamOverlap = 1;

  /// Content card: rounded on the leading edge only (rail side).
  static BorderRadius contentCardLeadingRadius([
    double radius = paneCornerRadius,
  ]) {
    return BorderRadius.only(
      topLeft: Radius.circular(radius),
      bottomLeft: Radius.circular(radius),
    );
  }
}
