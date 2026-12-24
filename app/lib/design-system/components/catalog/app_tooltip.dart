import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../platform/platform_desktop.dart';
import 'desktop_hover_label.dart';

/// Desktop explanations share one implementation; phones retain long-press tips.
class AppTooltip extends StatelessWidget {
  const AppTooltip({
    super.key,
    required this.message,
    required this.child,
    this.excludeFromSemantics = false,
    this.waitDuration,
    this.triggerMode,
    this.keyboardFocus = true,
    this.expressiveMobile = false,
  });

  final String message;
  final Widget child;
  final bool excludeFromSemantics;

  /// Kept for mobile hosts; desktop explanations consistently wait one second.
  final Duration? waitDuration;
  final TooltipTriggerMode? triggerMode;
  final bool keyboardFocus;
  final bool expressiveMobile;

  @override
  Widget build(BuildContext context) => isDesktop
      ? DesktopHoverLabel(
          message: message,
          excludeFromSemantics: excludeFromSemantics,
          triggerOnTap: triggerMode == TooltipTriggerMode.tap,
          keyboardFocus: keyboardFocus,
          child: child,
        )
      : expressiveMobile
      ? M3ETooltip(message: message, child: child)
      : Tooltip(
          message: message,
          excludeFromSemantics: excludeFromSemantics,
          waitDuration: waitDuration,
          triggerMode: triggerMode,
          child: child,
        );
}
