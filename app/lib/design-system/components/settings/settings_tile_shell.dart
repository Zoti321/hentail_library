import 'package:flutter/material.dart';

import '../lists/split_list_row.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

class SettingsTileShell extends StatelessWidget {
  const SettingsTileShell({
    super.key,
    required this.child,
    this.onTap,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    // Reports press into [SplitListRow] for press-only radius morph (do not
    // copy morph onto segmented bars / nav destinations). Overlay uses M3E.
    return InkWell(
      onTap: enabled ? onTap : null,
      onHighlightChanged: SplitListRow.pressReporterOf(context),
      overlayColor: m3eStateLayerOverlay(scheme.onSurface),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: child,
        ),
      ),
    );
  }
}
