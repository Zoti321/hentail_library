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
    final TextTheme textTheme = Theme.of(context).textTheme;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final TextStyle pathStyle = (textTheme.bodyMedium ?? const TextStyle())
        .copyWith(color: scheme.onSurface);
    final TextStyle labelStyle = (textTheme.labelSmall ?? const TextStyle())
        .copyWith(color: scheme.onSurfaceVariant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (fromLabel != null)
          Text(fromLabel!, style: labelStyle)
        else
          const SizedBox.shrink(),
        Text(fromPath, style: pathStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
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
        Text(toPath, style: pathStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
    );
  }
}
