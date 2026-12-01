import 'package:flutter/material.dart';

/// Shell layout metrics for the desktop content card.
abstract final class DesktopShellMetrics {
  static const double paneCornerRadius = 20;

  /// Logical px the content card paints under the rail trailing edge.
  ///
  /// Hairline only: larger values paint the content card over extended rail
  /// labels. The leading-radius cusp is filled by a rail-colored underlay in
  /// the content stack, not by tucking the full [paneCornerRadius] under the
  /// rail.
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
