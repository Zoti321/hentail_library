import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 首页阅读统计面板：并列展示累计读完漫画数和阅读时长。
class HomeActivityStatsCapsule extends StatelessWidget {
  const HomeActivityStatsCapsule({
    super.key,
    required this.title,
    required this.leftValue,
    required this.leftLabel,
    required this.rightValue,
    required this.rightLabel,
  });

  final String title;
  final String leftValue;
  final String leftLabel;
  final String rightValue;
  final String rightLabel;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final String semanticsLabel =
        '$title, $leftLabel $leftValue, $rightLabel $rightValue';

    return Semantics(
      container: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: TonalSurface(
        padding: EdgeInsets.all(theme.spacing.lg),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool stacked =
                constraints.maxWidth < 480 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.5;
            final Widget firstMetric = _MetricColumn(
              value: leftValue,
              label: leftLabel,
              alignment: stacked
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
            );
            final Widget secondMetric = _MetricColumn(
              value: rightValue,
              label: rightLabel,
              alignment: stacked
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
            );

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  title,
                  style: theme.typeScale.titleMedium.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: theme.spacing.md),
                if (stacked)
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      firstMetric,
                      Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: theme.spacing.md,
                        ),
                        child: Divider(height: 1, color: scheme.outlineVariant),
                      ),
                      secondMetric,
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Expanded(child: firstMetric),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: theme.spacing.lg,
                        ),
                        child: SizedBox(
                          height: 52,
                          child: VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: scheme.outlineVariant,
                          ),
                        ),
                      ),
                      Expanded(child: secondMetric),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MetricColumn extends StatelessWidget {
  const _MetricColumn({
    required this.value,
    required this.label,
    required this.alignment,
  });

  final String value;
  final String label;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final TextAlign textAlign = alignment == CrossAxisAlignment.center
        ? TextAlign.center
        : TextAlign.start;

    return Column(
      crossAxisAlignment: alignment,
      children: <Widget>[
        Text(
          label,
          textAlign: textAlign,
          style: theme.typeScale.bodySmall.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: theme.spacing.xs),
        Text(
          value,
          textAlign: textAlign,
          softWrap: true,
          style: theme.typeScale.headlineMedium.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
