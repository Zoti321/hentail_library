import 'package:eromi/design-system/design_system.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:eromi/features/resource_metadata/public/contracts.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

class MediaDashboard extends StatelessWidget {
  const MediaDashboard({super.key, required this.summary});

  final MediaOverview summary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final format = NumberFormat.decimalPattern(locale);
    final writable = math.max(
      summary.total - summary.disabled - summary.unsupported,
      0,
    );
    final completed = math.min(math.max(summary.completed, 0), writable);
    final progress = writable == 0 ? null : completed / writable;
    final processing = summary.pending + summary.processing;
    final emptyMessage = _emptyMessage(l10n, writable);
    final statuses = [
      _WritebackStatus(
        label: l10n.mediaWritten,
        count: completed,
        caption: l10n.mediaWritingCompletedCaption,
        icon: Symbols.check_circle,
        tone: _StatusTone.neutral,
      ),
      _WritebackStatus(
        label: l10n.mediaWritingProcessing,
        count: processing,
        caption: l10n.mediaWritingProcessingCaption,
        icon: Symbols.sync,
        tone: _StatusTone.active,
      ),
      _WritebackStatus(
        label: l10n.mediaWritingNeedsAttention,
        count: summary.failed,
        caption: l10n.mediaFailedCaption,
        icon: Symbols.error_outline,
        tone: _StatusTone.error,
      ),
      _WritebackStatus(
        label: l10n.writebackUnsupported,
        count: summary.unsupported,
        caption: l10n.mediaUnsupportedCaption,
        icon: Symbols.info,
        tone: _StatusTone.neutral,
      ),
      _WritebackStatus(
        label: l10n.mediaNotEnabled,
        count: summary.disabled,
        caption: l10n.mediaNotEnabledCaption,
        icon: Symbols.pause_circle,
        tone: _StatusTone.neutral,
      ),
    ];
    final countLabel = progress == null
        ? l10n.mediaWritingNoWritableResources
        : l10n.mediaWritingCompletedOf(
            format.format(completed),
            format.format(writable),
          );

    return Padding(
      padding: EdgeInsets.all(theme.spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.mediaWritingIntro,
            style: theme.typeScale.bodyMedium.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          SizedBox(height: theme.spacing.md),
          _CompletionSummary(
            percentage: progress == null
                ? '—'
                : NumberFormat.percentPattern(locale).format(progress),
            completedOf: countLabel,
            remaining: progress == null
                ? null
                : l10n.mediaWritingRemaining(
                    format.format(math.max(writable - completed, 0)),
                  ),
            progress: progress,
          ),
          if (emptyMessage != null) ...[
            SizedBox(height: theme.spacing.md),
            _InfoMessage(message: emptyMessage),
          ],
          SizedBox(height: theme.spacing.md),
          Wrap(
            spacing: theme.spacing.sm,
            runSpacing: theme.spacing.sm,
            children: [
              for (final status in statuses)
                _WritebackStatusBadge(
                  status: status,
                  count: format.format(status.count),
                  hasCount: status.count > 0,
                ),
            ],
          ),
        ],
      ),
    );
  }

  String? _emptyMessage(AppLocalizations l10n, int writable) {
    if (summary.localLibraries == 0) {
      return l10n.mediaWritingNoLocalLibraries;
    }
    if (summary.total == 0) {
      return l10n.mediaWritingNoResources;
    }
    if (summary.disabled == summary.total) {
      return l10n.mediaWritingAllDisabled;
    }
    if (writable == 0 && summary.unsupported > 0) {
      return l10n.mediaWritingAllUnsupported;
    }
    return null;
  }
}

class _CompletionSummary extends StatelessWidget {
  const _CompletionSummary({
    required this.percentage,
    required this.completedOf,
    required this.remaining,
    required this.progress,
  });

  final String percentage;
  final String completedOf;
  final String? remaining;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      container: true,
      label: '$percentage, $completedOf',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: theme.spacing.sm,
            runSpacing: theme.spacing.xs,
            children: [
              Text(
                percentage,
                style: theme.typeScale.headlineSmall.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                l10n.mediaWritingCompletedPercentLabel,
                style: theme.typeScale.bodyMedium.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '·',
                style: theme.typeScale.bodyMedium.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                completedOf,
                style: theme.typeScale.bodyMedium.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            SizedBox(height: theme.spacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
                color: scheme.primary,
              ),
            ),
            if (remaining != null) ...[
              SizedBox(height: theme.spacing.xs),
              Text(
                remaining!,
                style: theme.typeScale.bodySmall.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Symbols.info, size: 20, color: theme.colorScheme.onSurfaceVariant),
        SizedBox(width: theme.spacing.sm),
        Expanded(
          child: Text(
            message,
            style: theme.typeScale.bodyMedium.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

enum _StatusTone { neutral, active, error }

class _WritebackStatus {
  const _WritebackStatus({
    required this.label,
    required this.count,
    required this.caption,
    required this.icon,
    required this.tone,
  });

  final String label;
  final int count;
  final String caption;
  final IconData icon;
  final _StatusTone tone;
}

class _WritebackStatusBadge extends StatelessWidget {
  const _WritebackStatusBadge({
    required this.status,
    required this.count,
    required this.hasCount,
  });

  final _WritebackStatus status;
  final String count;
  final bool hasCount;

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final Color accent = switch ((status.tone, hasCount)) {
      (_StatusTone.error, true) => scheme.error,
      (_StatusTone.active, true) => scheme.primary,
      (_, false) => scheme.onSurfaceVariant,
      _ => scheme.onSurfaceVariant,
    };

    return AppTooltip(
      message: status.caption,
      child: Semantics(
        container: true,
        label: '${status.label}: $count. ${status.caption}',
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: theme.spacing.sm,
              vertical: theme.spacing.xs,
            ),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: theme.spacing.xs,
              runSpacing: 2,
              children: [
                Icon(status.icon, size: 18, color: accent),
                Text(
                  status.label,
                  softWrap: true,
                  style: theme.typeScale.labelMedium.copyWith(color: accent),
                ),
                Text(
                  count,
                  style: theme.typeScale.labelLarge.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
