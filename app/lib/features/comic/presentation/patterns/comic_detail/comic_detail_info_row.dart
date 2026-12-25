import 'package:flutter/material.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// KV 行：固定宽 label + 值（资源格式 / 路径等）。
class ComicDetailInfoRow extends StatelessWidget {
  const ComicDetailInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.tooltip,
  });

  final String label;
  final String value;
  final String? tooltip;

  static const int _valueMaxLines = 2;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ETypeScale type = theme.typeScale;
    final M3EColorScheme scheme = theme.colorScheme;
    final TextStyle valueStyle = type.bodySmall.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: kComicDetailMetaLabelWidth,
          child: Text(
            label,
            style: type.bodySmall.copyWith(
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
        ),
        SizedBox(width: theme.spacing.lg),
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final Widget valueWidget = Text(
                value,
                maxLines: _valueMaxLines,
                overflow: TextOverflow.ellipsis,
                style: valueStyle,
              );
              final String? explanation = tooltip;
              if (explanation == null) {
                return valueWidget;
              }

              final TextPainter painter = TextPainter(
                text: TextSpan(text: value, style: valueStyle),
                maxLines: _valueMaxLines,
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              )..layout(maxWidth: constraints.maxWidth);

              final bool overflow = painter.didExceedMaxLines;
              painter.dispose();
              if (!overflow) {
                return valueWidget;
              }
              return AppTooltip(
                message: explanation,
                excludeFromSemantics: true,
                child: valueWidget,
              );
            },
          ),
        ),
      ],
    );
  }
}
