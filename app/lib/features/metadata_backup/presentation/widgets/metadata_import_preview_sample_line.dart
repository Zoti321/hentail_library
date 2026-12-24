import 'package:eromi/design-system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:eromi/features/metadata_backup/presentation/widgets/ellipsis_middle_path.dart';

class MetadataImportPreviewSampleLine extends StatelessWidget {
  const MetadataImportPreviewSampleLine({
    super.key,
    required this.primary,
    required this.secondary,
    required this.path,
  });

  final String primary;
  final String secondary;
  final String path;

  @override
  Widget build(BuildContext context) {
    final String displayPath = ellipsisMiddlePath(path);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(primary, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(secondary, style: Theme.of(context).textTheme.bodySmall),
          LayoutBuilder(
            builder: (context, constraints) {
              final TextStyle? style = Theme.of(context).textTheme.bodySmall;
              final TextPainter measure = TextPainter(
                text: TextSpan(text: displayPath, style: style),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
                maxLines: 1,
              )..layout(maxWidth: constraints.maxWidth);
              final bool overflow =
                  measure.didExceedMaxLines || displayPath != path;
              measure.dispose();
              final Widget label = Semantics(
                label: path,
                excludeSemantics: true,
                child: Text(
                  displayPath,
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
              return overflow
                  ? AppTooltip(
                      message: path,
                      excludeFromSemantics: true,
                      child: label,
                    )
                  : label;
            },
          ),
        ],
      ),
    );
  }
}
