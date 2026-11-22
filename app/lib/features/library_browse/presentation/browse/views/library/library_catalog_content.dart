import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/domain/value_objects/browse_search_suggestion.dart';
import 'package:hentai_library/features/comic/public/providers/comic_cover_providers.dart';
import 'package:hentai_library/features/comic/public/providers/comic_detail_providers.dart';
import 'package:hentai_library/features/comic/public/ui/comic_card_actions.dart';
import 'package:hentai_library/features/comic/public/ui/comic_cover_content.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/search_snippet_spans.dart';
import 'package:hentai_library/features/series/public/l10n/series_l10n.dart';
import 'package:hentai_library/features/series/public/ui/series_card_actions.dart';
import 'package:hentai_library/features/series/public/ui/series_cover_content.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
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
    final AsyncValue<LibraryComicsCatalogState> comicsAsync = ref.watch(
      libraryComicsCatalogControllerProvider,
    );
    final AsyncValue<LibrarySeriesCatalogState> seriesAsync = ref.watch(
      librarySeriesCatalogControllerProvider,
    );
    final LibraryComicsCatalogState? comicsCatalog =
        target == LibraryDisplayTarget.comics
        ? stableComicsCatalogForKeyword(comicsAsync, keyword)
        : null;
    final LibrarySeriesCatalogState? seriesCatalog =
        target == LibraryDisplayTarget.series
        ? stableSeriesCatalogForKeyword(seriesAsync, keyword)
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

    final List<Widget> catalogSlivers = _catalogBodySlivers(
      context,
      ref,
      target: target,
      keyword: keyword,
      comicsCatalog: comicsCatalog,
      seriesCatalog: seriesCatalog,
      comicsAsync: comicsAsync,
      seriesAsync: seriesAsync,
      selection: selection,
      viewMode: viewMode,
      readPages: readPages,
    );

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
                onPageChanged: (int page) {
                  ref
                      .read(libraryPageFacadeProvider.notifier)
                      .setPage(target, page);
                },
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
    required AsyncValue<LibraryComicsCatalogState> comicsAsync,
    required AsyncValue<LibrarySeriesCatalogState> seriesAsync,
    required CatalogSelectionState selection,
    required Map<String, int> readPages,
  }) {
    final AppLocalizations l10n = context.l10n;
    final bool librarySelection = selection.isLibraryBrowseSelection;
    switch (target) {
      case LibraryDisplayTarget.comics:
        if (comicsCatalog == null) {
          return <Widget>[
            _pendingCatalogSliver(
              l10n: l10n,
              keyword: keyword,
              catalogAsync: comicsAsync,
            ),
          ];
        }
        if (comicsCatalog.items.isEmpty) {
          return <Widget>[
            _LibraryEmptySliver(
              title: comicsCatalog.isComicTableEmpty
                  ? l10n.libraryEmptyTitle
                  : l10n.libraryNoMatchTitle,
              suggestions: comicsCatalog.isComicTableEmpty
                  ? const <BrowseSearchSuggestion>[]
                  : comicsCatalog.suggestions,
            ),
          ];
        }
        final List<ComicBrowseViewObject> comics = comicsCatalog.items;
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
                    author: plainSearchSnippet(comic.searchSnippet),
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
                  final TextStyle subStyle = Theme.of(
                    context,
                  ).textTheme.bodySmall!;
                  final InlineSpan? snippetSpan = searchSnippetSpans(
                    comic.searchSnippet,
                    baseStyle: subStyle,
                    markStyle: subStyle.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  );
                  return ComicCardActions.fromBrowse(
                    key: ValueKey<String>(comic.comicId),
                    item: comic,
                    enabled: !librarySelection,
                    child: ComicCard(
                      title: comic.title,
                      subtitle: snippetSpan == null
                          ? l10n.comicDetailPageCount(comic.pageCount)
                          : null,
                      subtitleSpan: snippetSpan,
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
        if (seriesCatalog == null) {
          return <Widget>[
            _pendingCatalogSliver(
              l10n: l10n,
              keyword: keyword,
              catalogAsync: seriesAsync,
            ),
          ];
        }
        if (seriesCatalog.items.isEmpty) {
          return <Widget>[
            _LibraryEmptySliver(
              title: seriesCatalog.isSeriesTableEmpty
                  ? l10n.librarySeriesEmptyTitle
                  : l10n.libraryNoMatchTitle,
              suggestions: seriesCatalog.isSeriesTableEmpty
                  ? const <BrowseSearchSuggestion>[]
                  : seriesCatalog.suggestions,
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
                  final TextStyle subStyle = Theme.of(
                    context,
                  ).textTheme.bodySmall!;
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

/// 无可用快照时：仍在加载 → 居中进度；已结算（含 error）且有关键词 → 无匹配空态。
Widget _pendingCatalogSliver<T>({
  required AppLocalizations l10n,
  required String keyword,
  required AsyncValue<T> catalogAsync,
}) {
  if (catalogAsyncIsPending(catalogAsync)) {
    return const _LibraryLoadingSliver();
  }
  if (keyword.isNotEmpty) {
    return _LibraryEmptySliver(title: l10n.libraryNoMatchTitle);
  }
  return const _LibraryLoadingSliver();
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
    required this.title,
    this.suggestions = const <BrowseSearchSuggestion>[],
  });

  final String title;
  final List<BrowseSearchSuggestion> suggestions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 24),
        child: Column(
          children: <Widget>[
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (suggestions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final BrowseSearchSuggestion s in suggestions)
                    ActionChip(
                      label: Text(s.label),
                      onPressed: () {
                        if (s.kind == 'clear_facets') {
                          unawaited(
                            ref
                                .read(libraryPageFacadeProvider.notifier)
                                .resetFilters(clearKeyword: false),
                          );
                          return;
                        }
                        final String? next = s.replacementQuery;
                        if (next != null) {
                          ref
                              .read(libraryPageFacadeProvider.notifier)
                              .commitKeyword(next);
                        }
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
