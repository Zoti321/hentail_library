import 'package:flutter/material.dart';
import 'package:eromi/features/home/presentation/views/home/patterns/home_retry_notice.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/home/presentation/patterns/home/reading_duration_format.dart';
import 'package:eromi/features/home/presentation/views/home/home_page_metrics.dart';
import 'package:eromi/features/home/presentation/views/home/patterns/home_activity_stats_capsule.dart';
import 'package:eromi/features/home/presentation/views/home/patterns/home_bento_stat_card.dart';
import 'package:eromi/features/reading_stats/public.dart';
import 'package:eromi/shared/ui/patterns/home/home_aggregate_counts.dart';
import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

typedef HomeCatalogStat = ({String name, int count, VoidCallback open});

/// Personal center: reading activity, collection overview, metadata and utilities.
///
/// Today and lifetime reading duration; independent catalog-management shortcuts.
class HomeAggregateStatsSection extends StatelessWidget {
  const HomeAggregateStatsSection({
    super.key,
    required this.counts,
    required this.activityStats,
    this.onRetryCounts,
    this.onRetryActivity,
    this.onOpenAuthors,
    this.catalogStats,
    this.onOpenParodies,
    this.onOpenCharacters,
    this.onOpenTags,
  });

  final HomeAggregateCounts? counts;
  final ReadingActivityStats? activityStats;
  final VoidCallback? onRetryCounts;
  final VoidCallback? onRetryActivity;
  final VoidCallback? onOpenAuthors;
  final List<HomeCatalogStat>? catalogStats;
  final VoidCallback? onOpenParodies;
  final VoidCallback? onOpenCharacters;
  final VoidCallback? onOpenTags;

  @override
  Widget build(BuildContext context) {
    final WindowSizeClass sizeClass = PageLayoutSpec.of(context).sizeClass;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final AppLocalizations l10n = context.l10n;
    final _StatsScope scope = _StatsScope(
      counts: counts,
      activityStats: activityStats,
      l10n: l10n,
      palette: _HomeStatPalette(scheme),
      numberFormat: NumberFormat.decimalPattern(
        Localizations.localeOf(context).toString(),
      ),
      sizeClass: sizeClass,
      gap: HomePageMetrics.statCardGap(sizeClass),
      onRetryCounts: onRetryCounts,
      onRetryActivity: onRetryActivity,
      onOpenAuthors: onOpenAuthors,
      catalogStats: catalogStats,
      onOpenParodies: onOpenParodies,
      onOpenCharacters: onOpenCharacters,
      onOpenTags: onOpenTags,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.homeOverviewTitle,
          style: theme.typeScale.titleLarge.copyWith(color: scheme.onSurface),
        ),
        SizedBox(height: theme.spacing.md),
        _StatsGrid(scope: scope),
      ],
    );
  }
}

class _StatsScope {
  const _StatsScope({
    required this.counts,
    required this.activityStats,
    required this.l10n,
    required this.palette,
    required this.numberFormat,
    required this.sizeClass,
    required this.gap,
    required this.onRetryCounts,
    required this.onRetryActivity,
    required this.onOpenAuthors,
    required this.catalogStats,
    required this.onOpenParodies,
    required this.onOpenCharacters,
    required this.onOpenTags,
  });

  final HomeAggregateCounts? counts;
  final ReadingActivityStats? activityStats;
  final AppLocalizations l10n;
  final _HomeStatPalette palette;
  final NumberFormat numberFormat;
  final WindowSizeClass sizeClass;
  final double gap;
  final VoidCallback? onRetryCounts;
  final VoidCallback? onRetryActivity;
  final VoidCallback? onOpenAuthors;
  final List<HomeCatalogStat>? catalogStats;
  final VoidCallback? onOpenParodies;
  final VoidCallback? onOpenCharacters;
  final VoidCallback? onOpenTags;

  String formatCount(int? value) =>
      value == null ? '—' : numberFormat.format(value);
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    return _PersonalCenterGrid(scope: scope);
  }
}

class _PersonalCenterGrid extends StatelessWidget {
  const _PersonalCenterGrid({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double readableWidth =
            constraints.maxWidth /
            (MediaQuery.textScalerOf(context).scale(16) / 16);
        final bool compact = readableWidth < 760;
        final bool narrow = readableWidth < 360;
        final List<Widget> metadata = <Widget>[
          _AuthorStatCard(scope: scope),
          if (scope.catalogStats case final stats?) ...[
            for (final c in stats)
              HomeBentoStatCard(
                label: c.name,
                caption: scope.l10n.metadataTagCount(c.count),
                icon: Symbols.label,
                backgroundColor: scope.palette.tagsBackground,
                onBackgroundColor: scope.palette.tagsForeground,
                borderRadius: const BorderRadius.all(
                  Radius.circular(kTonalSurfaceRadius),
                ),
                minHeight: 108,
                layout: HomeBentoStatLayout.shortcut,
                onPressed: c.open,
              ),
          ] else ...[
            _ParodyStatCard(scope: scope),
            _CharacterStatCard(scope: scope),
            _TagStatCard(scope: scope),
          ],
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (scope.onRetryActivity case final retry?)
              HomeRetryNotice(
                message: scope.activityStats == null
                    ? scope.l10n.homeStatsUnavailable
                    : scope.l10n.homeStatsPrevious,
                onRetry: retry,
              ),
            _ActivityCapsule(scope: scope),
            SizedBox(height: scope.gap),
            if (scope.onRetryCounts case final retry?)
              HomeRetryNotice(
                message: scope.counts == null
                    ? scope.l10n.homeStatsUnavailable
                    : scope.l10n.homeStatsPrevious,
                onRetry: retry,
              ),
            if (narrow) ...<Widget>[
              _ComicStatCard(
                scope: scope,
                emphasis: HomeBentoStatEmphasis.hero,
              ),
              SizedBox(height: scope.gap),
              _SeriesStatCard(scope: scope),
            ] else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      flex: compact ? 1 : 3,
                      child: _ComicStatCard(
                        scope: scope,
                        emphasis: HomeBentoStatEmphasis.hero,
                      ),
                    ),
                    SizedBox(width: scope.gap),
                    Expanded(
                      flex: compact ? 1 : 2,
                      child: _SeriesStatCard(scope: scope),
                    ),
                  ],
                ),
              ),
            SizedBox(height: scope.gap * 1.5),
            if (narrow) ...<Widget>[
              for (int i = 0; i < metadata.length; i++) ...<Widget>[
                if (i > 0) SizedBox(height: scope.gap),
                metadata[i],
              ],
            ] else
              for (int i = 0; i < metadata.length; i += compact ? 2 : 4) ...[
                if (i > 0) SizedBox(height: scope.gap),
                _MetadataCardRow(
                  cards: metadata.skip(i).take(compact ? 2 : 4).toList(),
                  gap: scope.gap,
                ),
              ],
          ],
        );
      },
    );
  }
}

class _MetadataCardRow extends StatelessWidget {
  const _MetadataCardRow({required this.cards, required this.gap});
  final List<Widget> cards;
  final double gap;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: cards[i]),
        ],
      ],
    ),
  );
}

class _ActivityCapsule extends StatelessWidget {
  const _ActivityCapsule({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = scope.l10n;
    final ReadingActivityStats? stats = scope.activityStats;
    return HomeActivityStatsCapsule(
      title: l10n.homeActivityStatsTitle,
      todayValue: stats == null
          ? '—'
          : formatReadingDurationForDisplay(stats.todayDuration, l10n),
      todayLabel: l10n.homeReadingToday,
      totalValue: stats == null
          ? '—'
          : formatReadingDurationForDisplay(stats.totalDuration, l10n),
      totalLabel: l10n.homeReadingLifetime,
      upgradeNotice: stats?.showUpgradeNotice == true
          ? l10n.homeReadingUpgradeNotice
          : null,
    );
  }
}

class _ComicStatCard extends StatelessWidget {
  const _ComicStatCard({required this.scope, required this.emphasis});

  final _StatsScope scope;
  final HomeBentoStatEmphasis emphasis;

  @override
  Widget build(BuildContext context) {
    final _HomeStatPalette palette = scope.palette;
    return HomeBentoStatCard(
      label: scope.l10n.homeStatComics,
      valueText: scope.formatCount(scope.counts?.comicCount),
      caption: scope.counts == null
          ? '—'
          : scope.l10n.homeComicTotal(scope.counts!.comicCount),
      icon: Symbols.auto_stories,
      backgroundColor: palette.comicsBackground,
      onBackgroundColor: palette.comicsForeground,
      borderRadius: const BorderRadius.all(
        Radius.circular(kTonalSurfaceRadius),
      ),
      minHeight: emphasis == HomeBentoStatEmphasis.hero ? 132 : 104,
      emphasis: emphasis,
    );
  }
}

class _SeriesStatCard extends StatelessWidget {
  const _SeriesStatCard({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    final _HomeStatPalette palette = scope.palette;
    return HomeBentoStatCard(
      label: scope.l10n.homeStatSeries,
      valueText: scope.formatCount(scope.counts?.seriesCount),
      caption: scope.counts == null
          ? '—'
          : scope.l10n.homeSeriesCount(scope.counts!.seriesCount),
      icon: Symbols.collections_bookmark,
      backgroundColor: palette.seriesBackground,
      onBackgroundColor: palette.seriesForeground,
      borderRadius: const BorderRadius.all(
        Radius.circular(kTonalSurfaceRadius),
      ),
      minHeight: 132,
    );
  }
}

class _AuthorStatCard extends StatelessWidget {
  const _AuthorStatCard({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    final _HomeStatPalette palette = scope.palette;
    final int? count = scope.counts?.authorCount;
    return HomeBentoStatCard(
      label: scope.l10n.homeStatAuthors,
      caption: count == null
          ? '—'
          : count == 0
          ? scope.l10n.homeNoAuthors
          : scope.l10n.homeAuthorCount(count),
      icon: Symbols.draw,
      backgroundColor: palette.authorsBackground,
      onBackgroundColor: palette.authorsForeground,
      borderRadius: const BorderRadius.all(
        Radius.circular(kTonalSurfaceRadius),
      ),
      layout: HomeBentoStatLayout.shortcut,
      onPressed: scope.onOpenAuthors,
    );
  }
}

class _ParodyStatCard extends StatelessWidget {
  const _ParodyStatCard({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    final _HomeStatPalette palette = scope.palette;
    return HomeBentoStatCard(
      label: scope.l10n.metadataTabParodies,
      caption: scope.counts == null
          ? '—'
          : scope.l10n.metadataParodyCount(scope.counts!.parodyCount),
      icon: Symbols.theaters,
      backgroundColor: palette.parodiesBackground,
      onBackgroundColor: palette.parodiesForeground,
      borderRadius: const BorderRadius.all(
        Radius.circular(kTonalSurfaceRadius),
      ),
      minHeight: 108,
      layout: HomeBentoStatLayout.shortcut,
      onPressed: scope.onOpenParodies,
    );
  }
}

class _CharacterStatCard extends StatelessWidget {
  const _CharacterStatCard({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    final _HomeStatPalette palette = scope.palette;
    return HomeBentoStatCard(
      label: scope.l10n.metadataTabCharacters,
      caption: scope.counts == null
          ? '—'
          : scope.l10n.metadataCharacterCount(scope.counts!.characterCount),
      icon: Symbols.face_3,
      backgroundColor: palette.charactersBackground,
      onBackgroundColor: palette.charactersForeground,
      borderRadius: const BorderRadius.all(
        Radius.circular(kTonalSurfaceRadius),
      ),
      emphasis: HomeBentoStatEmphasis.compact,
      layout: HomeBentoStatLayout.shortcut,
      onPressed: scope.onOpenCharacters,
    );
  }
}

class _TagStatCard extends StatelessWidget {
  const _TagStatCard({required this.scope});

  final _StatsScope scope;

  @override
  Widget build(BuildContext context) {
    final _HomeStatPalette palette = scope.palette;
    return HomeBentoStatCard(
      label: scope.l10n.homeStatTags,
      caption: scope.counts == null
          ? '—'
          : scope.l10n.homeTagCount(scope.counts!.tagCount),
      icon: Symbols.label,
      backgroundColor: palette.tagsBackground,
      onBackgroundColor: palette.tagsForeground,
      borderRadius: const BorderRadius.all(
        Radius.circular(kTonalSurfaceRadius),
      ),
      minHeight: 108,
      layout: HomeBentoStatLayout.shortcut,
      onPressed: scope.onOpenTags,
    );
  }
}

class _HomeStatPalette {
  _HomeStatPalette(M3EColorScheme scheme)
    : comicsBackground = scheme.surfaceContainerHigh,
      comicsForeground = scheme.onSurface,
      seriesBackground = scheme.surfaceContainerHigh,
      seriesForeground = scheme.onSurface,
      authorsBackground = scheme.surfaceContainerLow,
      authorsForeground = scheme.onSurface,
      parodiesBackground = scheme.surfaceContainerLow,
      parodiesForeground = scheme.onSurface,
      charactersBackground = scheme.surfaceContainerLow,
      charactersForeground = scheme.onSurface,
      tagsBackground = scheme.surfaceContainerLow,
      tagsForeground = scheme.onSurface;

  final Color comicsBackground;
  final Color comicsForeground;
  final Color seriesBackground;
  final Color seriesForeground;
  final Color authorsBackground;
  final Color authorsForeground;
  final Color parodiesBackground;
  final Color parodiesForeground;
  final Color charactersBackground;
  final Color charactersForeground;
  final Color tagsBackground;
  final Color tagsForeground;
}
