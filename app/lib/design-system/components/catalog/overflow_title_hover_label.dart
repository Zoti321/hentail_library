import 'package:flutter/material.dart';

import '../../platform/platform_desktop.dart';
import 'desktop_hover_label.dart';

export 'desktop_hover_label.dart'
    show
        DesktopHoverLabel,
        kOverflowTitleHoverCursorOffset,
        kOverflowTitleHoverEdgeMargin,
        kOverflowTitleHoverLabelStyle,
        kOverflowTitleHoverMaxWidth,
        kOverflowTitleHoverWait;

/// Plain rectangular hover label for truncated catalog titles.
///
/// Placement matches other design-system overlays (see `anchored_menu.dart`):
/// insert into the **root** [Overlay], convert [PointerEvent.position] via
/// [RenderBox.globalToLocal], then fit inside the overlay bounds.
class OverflowTitleHoverLabel extends StatelessWidget {
  const OverflowTitleHoverLabel({
    super.key,
    required this.text,
    required this.style,
    this.maxLines = 1,
  });

  final String text;

  /// Style of the truncated in-place title (used only for overflow measure).
  final TextStyle style;
  final int maxLines;

  bool _isOverflowing(BuildContext context, BoxConstraints constraints) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: maxLines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: constraints.maxWidth);
    return painter.didExceedMaxLines;
  }

  @override
  Widget build(BuildContext context) {
    final Widget label = Text(
      text,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (!isDesktop) {
      return label;
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (!_isOverflowing(context, constraints)) {
          return label;
        }
        return DesktopHoverLabel(message: text, child: label);
      },
    );
  }
}
