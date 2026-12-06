import 'package:flutter/material.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// Compact old→new path comparison for migration / rename review rows.
class PathCompareBlock extends StatelessWidget {
  const PathCompareBlock({
    super.key,
    required this.fromPath,
    required this.toPath,
    this.fromLabel,
    this.toLabel,
  });

  final String fromPath;
  final String toPath;
  final String? fromLabel;
  final String? toLabel;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final TextStyle pathStyle = theme.typeScale.bodyMedium.copyWith(
      color: scheme.onSurface,
    );
    final TextStyle labelStyle = theme.typeScale.labelSmall.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (fromLabel != null)
          Text(fromLabel!, style: labelStyle)
        else
          const SizedBox.shrink(),
        SelectableText(fromPath, style: pathStyle, maxLines: 2),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Icon(
            Icons.arrow_downward,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (toLabel != null)
          Text(toLabel!, style: labelStyle)
        else
          const SizedBox.shrink(),
        SelectableText(toPath, style: pathStyle, maxLines: 2),
      ],
    );
  }
}
