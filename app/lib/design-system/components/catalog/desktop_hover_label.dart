import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../platform/platform_desktop.dart';

/// Desktop hover delay before showing the tip overlay.
const Duration kOverflowTitleHoverWait = Duration(seconds: 1);

/// Offset from the pointer tip to the label's top-left (tight to the cursor).
const Offset kOverflowTitleHoverCursorOffset = Offset(4, 8);

/// Max label width before soft-wrapping (Windows tooltip content width ~320).
const double kOverflowTitleHoverMaxWidth = 320;

/// Inset from the root overlay edges when fitting the label.
const double kOverflowTitleHoverEdgeMargin = 4;

/// Caption-scale label style: smaller and lighter than catalog titles so the
/// overlay reads as a crisp desktop hover tip rather than a bold title clone.
const TextStyle kOverflowTitleHoverLabelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w400,
  height: 1.25,
  letterSpacing: 0,
  color: Color(0xFF1A1A1A),
);

/// Desktop hover tip over an arbitrary [child]; shows [message] after
/// [kOverflowTitleHoverWait] near the pointer.
class DesktopHoverLabel extends StatefulWidget {
  const DesktopHoverLabel({
    super.key,
    required this.message,
    required this.child,
    this.cursor,
  });

  final String message;
  final Widget child;
  final MouseCursor? cursor;

  @override
  State<DesktopHoverLabel> createState() => _DesktopHoverLabelState();
}

class _DesktopHoverLabelState extends State<DesktopHoverLabel> {
  OverlayEntry? _entry;
  Timer? _hoverTimer;
  bool _hovering = false;
  Offset? _pointerGlobal;

  @override
  void dispose() {
    _hoverTimer?.cancel();
    _removeOverlay();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DesktopHoverLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) {
      _removeOverlay();
    }
  }

  void _onEnter(PointerEnterEvent event) {
    if (!isDesktop || widget.message.isEmpty) {
      return;
    }
    _hovering = true;
    _pointerGlobal = event.position;
    _hoverTimer?.cancel();
    _hoverTimer = Timer(kOverflowTitleHoverWait, _tryShowOverlay);
  }

  void _onHover(PointerHoverEvent event) {
    _pointerGlobal = event.position;
    _entry?.markNeedsBuild();
  }

  void _onExit(PointerExitEvent _) {
    _hovering = false;
    _pointerGlobal = null;
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _removeOverlay();
  }

  void _tryShowOverlay() {
    if (!mounted || !_hovering || _entry != null || _pointerGlobal == null) {
      return;
    }
    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    _entry = OverlayEntry(builder: _buildOverlay);
    overlay.insert(_entry!);
  }

  static Offset _fitToOverlay({
    required Offset preferredTopLeft,
    required Offset pointerLocal,
    required Size labelSize,
    required Size overlaySize,
  }) {
    const double margin = kOverflowTitleHoverEdgeMargin;
    final double maxLeft = math.max(
      margin,
      overlaySize.width - margin - labelSize.width,
    );
    final double maxTop = math.max(
      margin,
      overlaySize.height - margin - labelSize.height,
    );

    double left = preferredTopLeft.dx;
    double top = preferredTopLeft.dy;

    if (left + labelSize.width > overlaySize.width - margin) {
      left =
          pointerLocal.dx -
          kOverflowTitleHoverCursorOffset.dx -
          labelSize.width;
    }
    left = left.clamp(margin, maxLeft);

    if (top + labelSize.height > overlaySize.height - margin) {
      top =
          pointerLocal.dy -
          kOverflowTitleHoverCursorOffset.dy -
          labelSize.height;
    }
    top = top.clamp(margin, maxTop);

    return Offset(left, top);
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final Offset? pointerGlobal = _pointerGlobal;
    if (pointerGlobal == null || !mounted) {
      return const SizedBox.shrink();
    }

    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    final RenderBox? overlayBox =
        overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.hasSize || !overlayBox.attached) {
      return const SizedBox.shrink();
    }
    final Offset pointerLocal = overlayBox.globalToLocal(pointerGlobal);
    final Size overlaySize = overlayBox.size;

    final MediaQueryData media = MediaQuery.of(context);
    const TextStyle labelStyle = kOverflowTitleHoverLabelStyle;
    final double borderWidth = math.max(1 / media.devicePixelRatio, 0.5);
    const EdgeInsets labelPadding = EdgeInsets.symmetric(
      horizontal: 6,
      vertical: 3,
    );

    final double maxContentWidth = math.max(
      40,
      math.min(
        kOverflowTitleHoverMaxWidth,
        overlaySize.width -
            kOverflowTitleHoverEdgeMargin * 2 -
            labelPadding.horizontal -
            borderWidth * 2,
      ),
    );

    final TextPainter measure = TextPainter(
      text: TextSpan(text: widget.message, style: labelStyle),
      textDirection: Directionality.of(context),
      textScaler: media.textScaler,
    )..layout(maxWidth: maxContentWidth);

    final Size labelSize = Size(
      measure.width + labelPadding.horizontal + borderWidth * 2,
      measure.height + labelPadding.vertical + borderWidth * 2,
    );

    final Offset preferred = pointerLocal + kOverflowTitleHoverCursorOffset;
    final Offset fitted = _fitToOverlay(
      preferredTopLeft: preferred,
      pointerLocal: pointerLocal,
      labelSize: labelSize,
      overlaySize: overlaySize,
    );

    return IgnorePointer(
      child: Stack(
        children: <Widget>[
          Positioned(
            left: fitted.dx,
            top: fitted.dy,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(
                  color: const Color(0xFF767676),
                  width: borderWidth,
                ),
              ),
              child: Padding(
                padding: labelPadding,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxContentWidth),
                  child: Text(
                    widget.message,
                    style: labelStyle,
                    softWrap: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop || widget.message.isEmpty) {
      return widget.child;
    }
    return MouseRegion(
      cursor: widget.cursor ?? MouseCursor.defer,
      onEnter: _onEnter,
      onHover: _onHover,
      onExit: _onExit,
      child: widget.child,
    );
  }
}
