import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../catalog/app_tooltip.dart';
import '../../platform/platform_desktop.dart';

/// Expressive icon button with the application's accessible explanation policy.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.semanticLabel,
    this.variant = M3EIconButtonVariant.filled,
    this.size = M3EIconButtonSize.sm,
    this.shape = M3EIconButtonShapeVariant.round,
    this.width = M3EIconButtonWidth.defaultWidth,
    this.isSelected,
    this.selectedIcon,
    this.enableFeedback,
    this.haptic = M3EHapticFeedback.none,
    this.badgeValue,
    this.suppressInk = false,
    this.visualSize,
    this.decoration,
    this.isGroupConnected = false,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
    this.inflateHitTarget = true,
    this.matchParentConstraints = false,
    this.statesController,
    this.focusNode,
    this.autofocus = false,
    this.onFocusChange,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final String? semanticLabel;
  final M3EIconButtonVariant variant;
  final M3EIconButtonSize size;
  final M3EIconButtonShapeVariant shape;
  final M3EIconButtonWidth width;
  final bool? isSelected;
  final Widget? selectedIcon;
  final bool? enableFeedback;
  final M3EHapticFeedback haptic;
  final Object? badgeValue;
  final bool suppressInk;
  final Size? visualSize;
  final M3EIconButtonDecoration? decoration;
  final bool isGroupConnected;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool inflateHitTarget;
  final bool matchParentConstraints;
  final WidgetStatesController? statesController;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;

  @override
  Widget build(BuildContext context) {
    final Widget button = M3EIconButton(
      icon: icon,
      onPressed: onPressed,
      tooltip: isDesktop ? null : tooltip,
      semanticLabel: semanticLabel ?? tooltip,
      variant: variant,
      size: size,
      shape: shape,
      width: width,
      isSelected: isSelected,
      selectedIcon: selectedIcon,
      enableFeedback: enableFeedback,
      haptic: haptic,
      badgeValue: badgeValue,
      suppressInk: suppressInk,
      visualSize: visualSize,
      decoration: decoration,
      isGroupConnected: isGroupConnected,
      isFirstInGroup: isFirstInGroup,
      isLastInGroup: isLastInGroup,
      inflateHitTarget: inflateHitTarget,
      matchParentConstraints: matchParentConstraints,
      statesController: statesController,
      focusNode: focusNode,
      autofocus: autofocus,
      onFocusChange: onFocusChange,
    );
    final String? message = tooltip;
    return !isDesktop || message == null || message.isEmpty
        ? button
        : AppTooltip(
            message: message,
            excludeFromSemantics: true,
            child: button,
          );
  }
}
