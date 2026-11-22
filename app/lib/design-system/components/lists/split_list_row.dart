import 'package:flutter/material.dart';

import 'reorder_exclude.dart';
import 'split_drag_scope.dart';
import '../surfaces/tonal_surface.dart';
import '../../motion/effects_decorated_box.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// One row inside [SplitListGroup]; animates corner radius on press.
///
/// Press-only corner-radius morph is intentional for SplitList-style segmented
/// rows (and settings tiles that report press into this row). Do not copy the
/// morph onto [ExpressiveSegmentedBar], [ExpressiveNavDestination], chips, or
/// generic feature rows — those use flat M3E state layers only.
class SplitListRow extends StatefulWidget {
  const SplitListRow({
    super.key,
    required this.child,
    this.topRadius = kSplitListInnerRadius,
    this.bottomRadius = kSplitListInnerRadius,
    this.pressedRadius = kTonalSurfaceRadius,
    this.onTap,
    this.mouseCursor,
  });

  final Widget child;
  final double topRadius;
  final double bottomRadius;
  final double pressedRadius;
  final VoidCallback? onTap;
  final MouseCursor? mouseCursor;

  static ValueChanged<bool>? pressReporterOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_SplitRowScope>()
        ?.onPressChanged;
  }

  @override
  State<SplitListRow> createState() => _SplitListRowState();
}

class _SplitListRowState extends State<SplitListRow> {
  bool _pressed = false;

  /// 本次按下是否落在 [ReorderExclude] 区域（如行内「更多」按钮）内；
  /// 是则不触发行点击，避免点控件时误打开整行。
  bool _pressStartedInExclude = false;

  void _reportPress(bool pressed) {
    if (_pressed == pressed) {
      return;
    }
    setState(() => _pressed = pressed);
  }

  void _handleTap() {
    if (_pressStartedInExclude) {
      return;
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme colors = M3ETheme.of(context).colorScheme;
    final SplitDragScope? drag = SplitDragScope.maybeOf(context);
    final Widget child = widget.onTap == null
        ? widget.child
        : Listener(
            onPointerDown: (PointerDownEvent event) => _pressStartedInExclude =
                isPointerInReorderExclude(context, event.position),
            // InkWell kept for hit-testing + highlight→morph reporting; overlay
            // alphas come from [M3EStateOpacity] (do not invent local literals).
            child: InkWell(
              onTap: _handleTap,
              mouseCursor: widget.mouseCursor,
              onHighlightChanged: _reportPress,
              overlayColor: m3eStateLayerOverlay(colors.onSurface),
              child: widget.child,
            ),
          );

    final double topRadius =
        drag?.radius ?? (_pressed ? widget.pressedRadius : widget.topRadius);
    final double bottomRadius =
        drag?.radius ?? (_pressed ? widget.pressedRadius : widget.bottomRadius);

    return EffectsDecoratedBox(
      decoration: BoxDecoration(
        color: drag?.color ?? colors.surfaceContainer,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(topRadius),
          bottom: Radius.circular(bottomRadius),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: _SplitRowScope(onPressChanged: _reportPress, child: child),
      ),
    );
  }
}

/// InkWell / Material overlay colors aligned to [M3EStateOpacity].
///
/// Prefer [M3ETappable] for new custom surfaces. SplitList settings shells keep
/// InkWell so [InkWell.onHighlightChanged] can drive press-only radius morph.
WidgetStateProperty<Color?> m3eStateLayerOverlay(Color roleColor) {
  return WidgetStateProperty.resolveWith((Set<WidgetState> states) {
    if (states.contains(WidgetState.dragged)) {
      return roleColor.withValues(alpha: M3EStateOpacity.dragged);
    }
    if (states.contains(WidgetState.pressed)) {
      return roleColor.withValues(alpha: M3EStateOpacity.pressed);
    }
    if (states.contains(WidgetState.focused)) {
      return roleColor.withValues(alpha: M3EStateOpacity.focus);
    }
    if (states.contains(WidgetState.hovered)) {
      return roleColor.withValues(alpha: M3EStateOpacity.hover);
    }
    return null;
  });
}

class _SplitRowScope extends InheritedWidget {
  const _SplitRowScope({required this.onPressChanged, required super.child});

  final ValueChanged<bool> onPressChanged;

  @override
  bool updateShouldNotify(_SplitRowScope oldWidget) => false;
}
