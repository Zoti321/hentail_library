import 'package:flutter/material.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Today's duration is primary; lifetime duration remains secondary.
class HomeActivityStatsCapsule extends StatelessWidget {
  const HomeActivityStatsCapsule({
    super.key,
    required this.title,
    required this.todayValue,
    required this.todayLabel,
    required this.totalValue,
    required this.totalLabel,
    this.upgradeNotice,
  });

  final String title;
  final String todayValue;
  final String todayLabel;
  final String totalValue;
  final String totalLabel;
  final String? upgradeNotice;

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final notice = upgradeNotice;
    return Semantics(
      container: true,
      label:
          '$title, $todayLabel $todayValue, $totalLabel $totalValue${notice == null ? '' : ', $notice'}',
      excludeSemantics: true,
      child: TonalSurface(
        padding: EdgeInsets.all(theme.spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: theme.typeScale.titleMedium.copyWith(
                color: scheme.onSurface,
              ),
            ),
            SizedBox(height: theme.spacing.md),
            Text(
              todayLabel,
              style: theme.typeScale.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            SizedBox(height: theme.spacing.xs),
            Text(
              todayValue,
              softWrap: true,
              style: theme.typeScale.headlineMedium.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            SizedBox(height: theme.spacing.md),
            Text(
              '$totalLabel $totalValue',
              softWrap: true,
              style: theme.typeScale.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (notice != null) ...[
              SizedBox(height: theme.spacing.sm),
              Text(
                notice,
                style: theme.typeScale.bodySmall.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
