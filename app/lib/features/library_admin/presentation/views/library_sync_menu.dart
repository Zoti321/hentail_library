import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// A disabled menu row that can explain itself without invoking or dismissing
/// the menu. Tap works on touch screens and mouse hover remains available.
M3EMenuWidget disabledLibrarySyncEntry({
  required String label,
  required Widget leading,
  required String reason,
}) => M3EMenuWidget(
  enabled: false,
  semanticLabel: '$label. $reason',
  child: Tooltip(
    message: reason,
    waitDuration: kIconTooltipWait,
    triggerMode: TooltipTriggerMode.tap,
    excludeFromSemantics: true,
    child: Row(
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
      ],
    ),
  ),
);
