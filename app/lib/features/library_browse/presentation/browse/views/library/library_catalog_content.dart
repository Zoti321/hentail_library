import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_filter_reset_actions.dart';
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/features/series/public/library_series_browse_rules.dart';
import 'package:eromi/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/public/contracts.dart';
import 'package:eromi/features/comic/public/providers/comic_cover_providers.dart';
import 'package:eromi/features/comic/public/providers/comic_detail_providers.dart';
import 'package:eromi/features/comic/public/ui/comic_card_actions.dart';
import 'package:eromi/features/comic/public/ui/comic_cover_content.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/search_snippet_spans.dart';
import 'package:eromi/features/series/public/l10n/series_l10n.dart';
import 'package:eromi/features/series/public/ui/series_card_actions.dart';
import 'package:eromi/features/series/public/ui/series_cover_content.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';
import 'package:eromi/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:eromi/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Library browse catalog body: stable keyword snapshot, pending/empty/loading,
/// and comics/series grid/list + pagination slivers.
///
/// Page shell keeps IndexedStack, search chrome, toolbar, and peer warm-up.
class LibraryCatalogContent extends ConsumerWidget {
  const LibraryCatalogContent({
    super.key,
    required this.target,
    required this.viewMode,
    required this.horizontal,
    required this.headerToBodyGap,
    required this.bottomInset,
  });

  final LibraryDisplayTarget target;
  final CatalogViewMode viewMode;
  final double horizontal;
  final double headerToBodyGap;
  final double bottomInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String keyword = ref.watch(
      libraryQueryIntentProvider.select(
        (LibraryQueryIntent intent) => switch (target) {
          LibraryDisplayTarget.comics => intent.comicKeyword,
          LibraryDisplayTarget.series => intent.seriesKeyword,
        },
      ),
    );
    final catalog = switch (target) {
      LibraryDisplayTarget.comics => ref.watch(
        libraryComicsCatalogControllerProvider,
      ),
      LibraryDisplayTarget.series => ref.watch(
        librarySeriesCatalogControllerProvider,
      ),
    };
    final LibraryComicsCatalogState? comicsCatalog =
        target == LibraryDisplayTarget.comics
        ? ref.watch(libraryVisibleComicsProvider)
        : null;
    final LibrarySeriesCatalogState? seriesCatalog =
        target == LibraryDisplayTarget.series
        ? ref.watch(libraryVisibleSeriesProvider)
        : null;
    final Map<String, int> readPages = target == LibraryDisplayTarget.comics
        ? (ref.watch(comicReadPageIndexByIdProvider).value ??
              const <String, int>{})
        : const <String, int>{};
    final CatalogSelectionState selection = ref.watch(catalogSelectionProvider);
    final LibraryPagination? pagination = switch (target) {
      LibraryDisplayTarget.comics => comicsCatalog?.pagination,
      LibraryDisplayTarget.series => seriesCatalog?.pagination,
    };

    final failed = catalog.hasError && !catalog.isLoading;
    // Random order only changes on explicit refresh. Never show invalidated rows.
    final expiredRandom =
        target == LibraryDisplayTarget.series &&
        pagination == null &&
        catalog.hasValue &&
        !catalog.isLoading &&
        !failed &&
        ref.watch(librarySeriesTabSortOptionProvider).field ==
            LibrarySeriesSortField.random;
    final List<Widget> catalogSlivers = <Widget>[
      if (failed || expiredRandom)
        _CatalogFailureSliver(
          expiredRandom: expiredRandom,
          target: target,
          keyword: keyword,
          hasSnapshot: pagination != null,
        ),
      if (pagination == null && !failed && !expiredRandom)
        const _LibraryLoadingSliver(),
      if (pagination != null)
        ..._catalogBodySlivers(
          context,
          ref,
          target: target,
          keyword: keyword,
          comicsCatalog: comicsCatalog,
          seriesCatalog: seriesCatalog,
          selection: selection,
          viewMode: viewMode,
          readPages: readPages,
        ),
    ];

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            headerToBodyGap,
            horizontal,
            0,
          ),
          sliver: catalogSlivers.length == 1
              ? catalogSlivers.first
              : SliverMainAxisGroup(slivers: catalogSlivers),
        ),
        if (pagination != null && pagination.totalPages > 1)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontal,
              Spacing.space16,
              horizontal,
              bottomInset,
            ),
            sliver: SliverToBoxAdapter(
              child: Pagination(
                page: pagination.page,
                totalPages: pagination.totalPages,
                totalItems: pagination.totalCount,
                onPageChanged: (int page) => ref
                    .read(libraryPageFacadeProvider.notifier)
                    .setPage(target, page),
              ),
            ),
          )
        else
          SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
      ],
    );
  }

  static void _openComicDetail(WidgetRef ref, String comicId) {
    ref.read(comicDetailReturnSeriesProvider.notifier).clear();
    ref.read(appNavigatorProvider).pushComicDetail(comicId);
  }

  static void _openSeriesDetail(WidgetRef ref, String seriesId) {
    ref.read(appNavigatorProvider).pushSeriesDetail(seriesId);
  }

  static List<Widget> _catalogBodySlivers(
    BuildContext context,
    WidgetRef ref, {
    required LibraryDisplayTarget target,
    required String keyword,
    required CatalogViewMode viewMode,
    required LibraryComicsCatalogState? comicsCatalog,
    required LibrarySeriesCatalogState? seriesCatalog,
    required CatalogSelectionState selection,
    required Map<String, int> readPages,
  }) {
    final AppLocalizations l10n = context.l10n;
    final bool librarySelection = selection.isLibraryBrowseSelection;
    switch (target) {
      case LibraryDisplayTarget.comics:
        if (comicsCatalog!.items.isEmpty) {
          return <Widget>[
            _LibraryEmptySliver(
              target: target,
              keyword: keyword,
              total: comicsCatalog.displayedCount,
              suggestions: comicsCatalog.suggestions,
            ),
          ];
        }
        final List<ComicBrowseViewObject> comics = comicsCatalog.items;
        final grouped =
            ref
                .watch(activeLibraryComicFiltersProvider)
                .value
                ?.chips
                .groupCatalogId !=
            null;
        if (viewMode == CatalogViewMode.list) {
          return <Widget>[
            CatalogListSliver(
              itemCount: comics.length,
              itemBuilder: (BuildContext context, int index) {
                final ComicBrowseViewObject comic = comics[index];
                return ComicCardActions.fromBrowse(
                  item: comic,
                  enabled: !librarySelection,
                  child: ComicListItem(
                    title: comic.title,
                    author: grouped
                        ? comic.groupChipName ?? l10n.chipFilterUnassigned
                        : plainSearchSnippet(comic.searchSnippet),
                    pageLabel: l10n.comicDetailPageCount(comic.pageCount),
                    tagLabels: comic.tagNames,
                    cover: ComicCoverContent(
                      comicId: comic.comicId,
                      gridIndex: index,
                      coverViewportScope: CoverViewportScopes.library,
                    ),
                    readProgress: comicReadProgressFor(
                      pageIndex: readPages[comic.comicId],
                      pageCount: comic.pageCount,
                    ),
                    selectionMode: librarySelection,
                    selected: selection.selectedIds.contains(comic.comicId),
                    onTap: () => _openComicDetail(ref, comic.comicId),
                    onSelectionChanged: (_) => ref
                        .read(catalogSelectionProvider.notifier)
                        .toggle(comic.comicId),
                  ),
                );
              },
            ),
          ];
        }
        return <Widget>[
          CatalogGridSliver(
            horizontalMargin: 0,
            itemCount: comics.length,
            itemBuilder:
                (BuildContext context, int index, CatalogGridLayout _) {
                  final ComicBrowseViewObject comic = comics[index];
                  final TextStyle subStyle = Theme.of(context)
                      .textTheme
                      .bodySmall!;
                  final InlineSpan? snippetSpan = searchSnippetSpans(
                    comic.searchSnippet,
                    baseStyle: subStyle,
                    markStyle: subStyle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  );
                  return ComicCardActions.fromBrowse(
                    key: grouped
                        ? ValueKey((comic.comicId, comic.groupChipName))
                        : ValueKey<String>(comic.comicId),
                    item: comic,
                    enabled: !librarySelection,
                    child: ComicCard(
                      title: comic.title,
                      subtitle: grouped
                          ? comic.groupChipName ?? l10n.chipFilterUnassigned
                          : snippetSpan == null
                          ? l10n.comicDetailPageCount(comic.pageCount)
                          : null,
                      subtitleSpan: grouped ? null : snippetSpan,
                      cover: ComicCoverContent(
                        comicId: comic.comicId,
                        gridIndex: index,
                        coverViewportScope: CoverViewportScopes.library,
                      ),
                      readProgress: comicReadProgressFor(
                        pageIndex: readPages[comic.comicId],
                        pageCount: comic.pageCount,
                      ),
                      selectionMode: librarySelection,
                      selected: selection.selectedIds.contains(comic.comicId),
                      onTap: () => _openComicDetail(ref, comic.comicId),
                      onSelectionChanged: (_) => ref
                          .read(catalogSelectionProvider.notifier)
                          .toggle(comic.comicId),
                    ),
                  );
                },
          ),
        ];
      case LibraryDisplayTarget.series:
        if (seriesCatalog!.items.isEmpty) {
          return <Widget>[
            _LibraryEmptySliver(
              target: target,
              keyword: keyword,
              total: seriesCatalog.displayedCount,
              suggestions: seriesCatalog.suggestions,
            ),
          ];
        }
        final List<SeriesBrowseViewObject> series = seriesCatalog.items;
        if (viewMode == CatalogViewMode.list) {
          return <Widget>[
            CatalogListSliver(
              itemCount: series.length,
              itemBuilder: (BuildContext context, int index) {
                final SeriesBrowseViewObject s = series[index];
                return SeriesCardActions.fromBrowse(
                  item: (seriesId: s.id, name: s.name),
                  enabled: !librarySelection,
                  child: ComicListItem(
                    title: s.name,
                    author: plainSearchSnippet(s.searchSnippet),
                    pageLabel: context.l10n.seriesVolumeCountLabel(
                      s.volumeCount,
                    ),
                    cover: SeriesCoverContent(
                      seriesId: s.id,
                      gridIndex: index,
                      coverViewportScope: CoverViewportScopes.library,
                    ),
                    onTap: () => _openSeriesDetail(ref, s.id),
                  ),
                );
              },
            ),
          ];
        }
        return <Widget>[
          CatalogGridSliver(
            horizontalMargin: 0,
            hasSubtitle: true,
            itemCount: series.length,
            itemBuilder:
                (BuildContext context, int index, CatalogGridLayout _) {
                  final SeriesBrowseViewObject s = series[index];
                  final TextStyle subStyle = Theme.of(context)
                      .textTheme
                      .bodySmall!;
                  final InlineSpan? snippetSpan = searchSnippetSpans(
                    s.searchSnippet,
                    baseStyle: subStyle,
                    markStyle: subStyle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  );
                  return SeriesCardActions.fromBrowse(
                    key: ValueKey<String>('library-series-${s.id}'),
                    item: (seriesId: s.id, name: s.name),
                    enabled: !librarySelection,
                    child: ComicCard(
                      title: s.name,
                      subtitle: snippetSpan == null
                          ? context.l10n.seriesVolumeCountLabel(s.volumeCount)
                          : null,
                      subtitleSpan: snippetSpan,
                      cover: SeriesCoverContent(
                        seriesId: s.id,
                        gridIndex: index,
                        coverViewportScope: CoverViewportScopes.library,
                      ),
                      onTap: () => _openSeriesDetail(ref, s.id),
                    ),
                  );
                },
          ),
        ];
    }
  }
}

class _CatalogFailureSliver extends ConsumerWidget {
  const _CatalogFailureSliver({
    required this.target,
    required this.keyword,
    required this.expiredRandom,
    required this.hasSnapshot,
  });
  final LibraryDisplayTarget target;
  final String keyword;
  final bool expiredRandom;
  final bool hasSnapshot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final comics = target == LibraryDisplayTarget.comics;
    final message = expiredRandom
        ? l10n.libraryRandomSeriesExpired
        : hasSnapshot
        ? l10n.libraryShowingPrevious
        : keyword.isNotEmpty
        ? l10n.librarySearchFailed
        : comics
        ? l10n.libraryComicsLoadFailed
        : l10n.librarySeriesLoadFailed;
    void retryCatalog() {
      if (comics) {
        if (!ref.read(libraryComicsCatalogControllerProvider).isLoading) {
          ref.invalidate(libraryComicsCatalogControllerProvider);
        }
      } else if (!ref.read(librarySeriesCatalogControllerProvider).isLoading) {
        ref.invalidate(librarySeriesCatalogControllerProvider);
      }
    }

    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: hasSnapshot ? 8 : 48),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(message, textAlign: TextAlign.center),
            ),
            ActionChip(
              label: Text(
                expiredRandom ? l10n.libraryRefresh : l10n.commonRetry,
              ),
              onPressed: retryCatalog,
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryLoadingSliver extends StatelessWidget {
  const _LibraryLoadingSliver();

  @override
  Widget build(BuildContext context) {
    final double bodyHeight = MediaQuery.sizeOf(context).height * 0.45;
    return SliverToBoxAdapter(
      child: SizedBox(
        height: bodyHeight,
        child: const Center(
          child: M3ELoadingIndicator(
            variant: M3ELoadingIndicatorVariant.defaultStyle,
            size: 48,
          ),
        ),
      ),
    );
  }
}

class _LibraryEmptySliver extends ConsumerWidget {
  const _LibraryEmptySliver({
    required this.target,
    required this.keyword,
    required this.total,
    required this.suggestions,
  });

  final LibraryDisplayTarget target;
  final String keyword;
  final int total;
  final List<BrowseSearchSuggestion> suggestions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final filtered = ref.watch(libraryFilterCountProvider(target)) > 0;
    final limited = filtered || keyword.isNotEmpty;
    final comics = target == LibraryDisplayTarget.comics;
    final id = ref.watch(browseLibraryIdProvider);
    final empty = total == 0 && id != null;
    final title = limited
        ? l10n.libraryNoMatchTitle
        : empty
        ? (comics ? l10n.libraryEmptyTitle : l10n.librarySeriesEmptyTitle)
        : (comics ? l10n.libraryNoVisibleComics : l10n.libraryNoVisibleSeries);
    final replacements = <String>{
      for (final suggestion in suggestions)
        if (suggestion.replacementQuery?.trim() case final String word
            when word.isNotEmpty && word != keyword)
          word,
    };
    final warnAge =
        filtered &&
        ref.watch(libraryActiveAgeRestrictionFilterProvider) !=
            LibraryAgeRestrictionFilter.unrestricted;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
        child: Column(
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (warnAge) Text(l10n.libraryClearAgeWarning),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (keyword.isNotEmpty)
                  ActionChip(
                    label: Text(l10n.libraryClearSearchTerm),
                    onPressed: () => ref
                        .read(libraryPageFacadeProvider.notifier)
                        .clearActiveKeyword(),
                  ),
                if (filtered)
                  LibraryFilterResetActions.suggestion(
                    key: ValueKey((id, target, keyword)),
                    keyword: keyword,
                  ),
                if (keyword.isNotEmpty)
                  for (final replacement in replacements)
                    ActionChip(
                      label: Text(l10n.librarySearchInstead(replacement)),
                      onPressed: () => ref
                          .read(libraryPageFacadeProvider.notifier)
                          .commitKeyword(replacement),
                    ),
                if (!limited && !comics)
                  ActionChip(
                    label: Text(l10n.libraryViewComics),
                    onPressed: () => ref
                        .read(libraryPageFacadeProvider.notifier)
                        .selectDisplayTarget(LibraryDisplayTarget.comics),
                  ),
                if (!limited && comics && empty)
                  _SyncLibraryAction(libraryId: id),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncLibraryAction extends ConsumerWidget {
  const _SyncLibraryAction({required this.libraryId});
  final String libraryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sync = ref.watch(librarySyncStateProvider);
    final label = !sync.running
        ? l10n.librarySyncThisLibrary
        : switch (sync.activity.statusFor(libraryId)) {
            LibrarySyncRowStatus.syncing => l10n.librarySyncInProgress,
            LibrarySyncRowStatus.queued => l10n.librarySyncQueued,
            _ => l10n.librarySyncBlocked,
          };
    return ActionChip(
      label: Text(label),
      onPressed: sync.running
          ? null
          : () => ref
                .read(libraryManagementCommandsProvider)
                .scanLibrary(context, libraryId),
    );
  }
}
