import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ViewFocusEvent, ViewFocusState;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../platform/platform_desktop.dart';
import '../overlays/overlay_route_scope.dart';

const Duration kOverflowTitleHoverWait = Duration(seconds: 1);
const Offset kOverflowTitleHoverCursorOffset = Offset(4, 8);
const double kOverflowTitleHoverMaxWidth = 320;
const double kOverflowTitleHoverEdgeMargin = 4;
const TextStyle kOverflowTitleHoverLabelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w400,
  height: 1.25,
  letterSpacing: 0,
);

/// One themed, stationary desktop explanation per root overlay. Pointer users
/// may cross the gap and read the label; focus stays on the original control.
class DesktopHoverLabel extends StatefulWidget {
  const DesktopHoverLabel({
    super.key,
    required this.message,
    required this.child,
    this.cursor,
    this.keyboardFocus = true,
    this.excludeFromSemantics = true,
    this.triggerOnTap = false,
  });

  final String message;
  final Widget child;
  final MouseCursor? cursor;
  final bool keyboardFocus;
  final bool excludeFromSemantics;
  final bool triggerOnTap;

  @override
  State<DesktopHoverLabel> createState() => _DesktopHoverLabelState();
}

class _DesktopHoverLabelState extends State<DesktopHoverLabel>
    with WidgetsBindingObserver {
  static final Expando<_DesktopHoverLabelState> _active = Expando();
  final GlobalKey _labelKey = GlobalKey();
  OverlayEntry? _entry;
  OverlayState? _overlay;
  Timer? _timer;
  bool _hovering = false;
  bool _focused = false;
  bool _suppressed = false;
  bool _pointerInteraction = false;
  Offset? _pointerGlobal;
  Offset? _anchor;
  OverlayRouteScopeSnapshot? _scope;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointer);
    FocusManager.instance.addEarlyKeyEventHandler(_handleKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false) {
      _dismiss();
    } else {
      _entry?.markNeedsBuild();
    }
  }

  @override
  void didUpdateWidget(covariant DesktopHoverLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) {
      _dismiss();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _dismiss();
    }
  }

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.state == ViewFocusState.unfocused) {
      _dismiss();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_handlePointer);
    FocusManager.instance.removeEarlyKeyEventHandler(_handleKey);
    _dismiss();
    super.dispose();
  }

  Rect? _rect(BuildContext? target) {
    final RenderObject? render = target?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    return render.localToGlobal(Offset.zero) & render.size;
  }

  void _handlePointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerSignalEvent) {
      _pointerInteraction = true;
      _dismiss();
      return;
    }
    if (_entry == null || event is! PointerHoverEvent) {
      return;
    }
    final Rect? target = _rect(context);
    final Rect? label = _rect(_labelKey.currentContext);
    if (target == null ||
        label == null ||
        !target.expandToInclude(label).inflate(8).contains(event.position)) {
      _dismiss();
    }
  }

  KeyEventResult _handleKey(KeyEvent event) {
    if (event is KeyDownEvent) {
      _pointerInteraction = false;
    }
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      final bool visible = _entry != null;
      _dismiss();
      return visible ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  void _schedule() {
    if (!isDesktop || widget.message.isEmpty || _suppressed) {
      return;
    }
    _timer?.cancel();
    _overlay = Overlay.of(context, rootOverlay: true);
    final _DesktopHoverLabelState? previous = _active[_overlay!];
    if (previous != this) {
      previous?._dismiss();
    }
    _active[_overlay!] = this;
    _timer = Timer(kOverflowTitleHoverWait, () => _show());
  }

  void _show({bool explicit = false}) {
    if (!mounted ||
        _suppressed ||
        (!explicit && !_hovering && !_focused) ||
        _entry != null ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    final Rect? target = _rect(context);
    if (target == null) {
      return;
    }
    _anchor = _hovering ? _pointerGlobal : target.bottomLeft;
    _overlay ??= Overlay.of(context, rootOverlay: true);
    final _DesktopHoverLabelState? previous = _active[_overlay!];
    if (previous != this) {
      previous?._dismiss();
    }
    _active[_overlay!] = this;
    _scope = OverlayRouteScopeSnapshot.capture(context);
    _entry = OverlayEntry(builder: _buildOverlay);
    _overlay!.insert(_entry!);
  }

  void _dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
    _suppressed = _hovering || _focused;
    if (_overlay != null && _active[_overlay!] == this) {
      _active[_overlay!] = null;
    }
  }

  void _onFocus(bool focused) {
    _focused = focused;
    if (!focused) {
      _dismiss();
      if (!_hovering) {
        _suppressed = false;
      }
    } else if (widget.keyboardFocus &&
        !_pointerInteraction &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      _suppressed = false;
      _schedule();
    }
  }

  Widget _buildOverlay(BuildContext overlayContext) {
    final RenderBox overlayBox =
        _overlay!.context.findRenderObject()! as RenderBox;
    final Size overlaySize = overlayBox.size;
    final Offset anchor = overlayBox.globalToLocal(_anchor!);
    final MediaQueryData media = MediaQuery.of(context);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextStyle style = kOverflowTitleHoverLabelStyle.copyWith(
      color: colors.onSurface,
      fontFamily: Theme.of(context).textTheme.bodySmall?.fontFamily,
    );
    const EdgeInsets padding = EdgeInsets.symmetric(horizontal: 8, vertical: 5);
    const double margin = kOverflowTitleHoverEdgeMargin;
    final double maxWidth = math.max(
      1,
      math.min(
        kOverflowTitleHoverMaxWidth,
        overlaySize.width - margin * 2 - padding.horizontal - 2,
      ),
    );
    final TextPainter measure = TextPainter(
      text: TextSpan(text: widget.message, style: style),
      textDirection: Directionality.of(context),
      textScaler: media.textScaler,
    )..layout(maxWidth: maxWidth);
    final Size size = Size(
      measure.width + padding.horizontal + 2,
      measure.height + padding.vertical + 2,
    );
    final double preferredLeft = anchor.dx + kOverflowTitleHoverCursorOffset.dx;
    final double preferredTop = anchor.dy + kOverflowTitleHoverCursorOffset.dy;
    final double left =
        (preferredLeft + size.width > overlaySize.width - margin
                ? anchor.dx - size.width - kOverflowTitleHoverCursorOffset.dx
                : preferredLeft)
            .clamp(
              margin,
              math.max(margin, overlaySize.width - size.width - margin),
            );
    final double top =
        (preferredTop + size.height > overlaySize.height - margin
                ? anchor.dy - size.height - kOverflowTitleHoverCursorOffset.dy
                : preferredTop)
            .clamp(
              margin,
              math.max(margin, overlaySize.height - size.height - margin),
            );
    measure.dispose();
    return Positioned(
      left: left,
      top: top,
      child: OverlayRouteScope(
        scope: _scope!,
        child: ExcludeSemantics(
          child: MouseRegion(
            onExit: _onLabelExit,
            child: Container(
              key: _labelKey,
              constraints: BoxConstraints(
                maxWidth: maxWidth + padding.horizontal + 2,
                maxHeight: math.max(1, overlaySize.height - margin * 2),
              ),
              padding: padding,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                border: Border.fromBorderSide(
                  BorderSide(color: colors.outline),
                ),
                borderRadius: BorderRadius.circular(4),
              ),
              child: SingleChildScrollView(
                child: Text(
                  widget.message,
                  style: style,
                  softWrap: true,
                  textScaler: media.textScaler,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _onLabelExit(PointerExitEvent event) {
    if (!(_rect(context)?.inflate(8).contains(event.position) ?? false)) {
      _dismiss();
    }
  }

  void _onTargetEnter(PointerEnterEvent event) {
    _hovering = true;
    _suppressed = false;
    _pointerGlobal = event.position;
    _schedule();
  }

  void _onTargetExit(PointerExitEvent event) {
    _hovering = false;
    _timer?.cancel();
    if (_entry == null) {
      _suppressed = false;
    }
  }

  void _onExplicitTap() {
    _suppressed = false;
    _show(explicit: true);
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop || widget.message.isEmpty) {
      return widget.child;
    }
    final Widget target = Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: _onFocus,
      child: MouseRegion(
        cursor: widget.cursor ?? MouseCursor.defer,
        onEnter: _onTargetEnter,
        onHover: (event) => _pointerGlobal = event.position,
        onExit: _onTargetExit,
        child: widget.triggerOnTap
            ? GestureDetector(onTap: _onExplicitTap, child: widget.child)
            : widget.child,
      ),
    );
    return widget.excludeFromSemantics
        ? target
        : Semantics(tooltip: widget.message, child: target);
  }
}
