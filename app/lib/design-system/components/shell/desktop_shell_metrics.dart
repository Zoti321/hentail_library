import 'package:flutter/material.dart';

/// Shell layout metrics for the desktop content card.
abstract final class DesktopShellMetrics {
  static const double paneCornerRadius = 20;

  /// Logical px the content card paints under the rail trailing edge.
  ///
  /// Must be ≥ [paneCornerRadius]: the content card's leading [ClipRRect]
  /// punches a quarter-circle cusp against the square rail. A 1px nudge only
  /// hides AA hairlines; tucking the full radius under opaque rail pixels
  /// closes the visible notch (worse on transparent pages / FadeThrough).
  static const double contentRailSeamOverlap = paneCornerRadius;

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
