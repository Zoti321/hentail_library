import 'dart:async';

import 'package:hentai_library/features/series/public/l10n/series_l10n.dart';
import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/comic/domain/value_objects/browse_search_suggestion.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/features/series/public/ui/series_card_actions.dart';
import 'package:hentai_library/features/series/public/ui/series_cover_content.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_inactive_subscription.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_filter_sort_sheet.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_overflow_entries.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/search_snippet_spans.dart';
import 'package:hentai_library/shared/ui/catalog/selection/library_selection_header.dart';
import 'package:hentai_library/features/comic/public/providers/comic_cover_providers.dart';
import 'package:hentai_library/features/comic/public/providers/comic_detail_providers.dart';
import 'package:hentai_library/features/comic/public/ui/comic_card_actions.dart';
import 'package:hentai_library/features/comic/public/ui/comic_cover_content.dart';
import 'package:hentai_library/features/comic/public/ui/comic_catalog_selection_actions.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/patterns/library/library_catalog_toolbar.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/patterns/library/library_page_header.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/features/library_admin/public.dart';

/// 库页（MD3E 生产实现）：页头 + 漫画 / 系列 Tab + 真 Sliver 网格 + 分页。
///
/// 双 Tab 以 [IndexedStack] 保活，隐藏侧 [TickerMode] 关闭；目录用
/// [CatalogGridSliver] / [CatalogListSliver] 懒构建，避免 shrinkWrap 整页 layout
/// 与 Peer 过渡双树。
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  final ScrollController _comicsScrollController = ScrollController();
  final ScrollController _seriesScrollController = ScrollController();
  final TextEditingController _comicsSearchController =
      TextEditingController();
  final TextEditingController _seriesSearchController =
      TextEditingController();
  CatalogViewMode _viewMode = CatalogViewMode.grid;

  /// 首帧后再挂非活跃 Tab / 预热其 catalog，避免与活跃 Tab 抢首屏。
  bool _keepAlivePeerTab = false;
  bool _warmInactiveCatalogs = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _keepAlivePeerTab = true;
        _warmInactiveCatalogs = true;
      });
    });
  }

  @override
  void dispose() {
    _comicsScrollController.dispose();
    _seriesScrollController.dispose();
    _comicsSearchController.dispose();
    _seriesSearchController.dispose();
    super.dispose();
  }

  ScrollController _controllerFor(LibraryDisplayTarget target) {
    return switch (target) {
      LibraryDisplayTarget.comics => _comicsScrollController,
      LibraryDisplayTarget.series => _seriesScrollController,
    };
  }

  void _jumpActiveToTop(LibraryDisplayTarget target) {
    final ScrollController controller = _controllerFor(target);
    if (controller.hasClients && controller.offset > 0) {
      controller.jumpTo(0);
    }
  }

  void _scrollActiveToTop(LibraryDisplayTarget target) {
    final ScrollController controller = _controllerFor(target);
    if (!controller.hasClients) {
      return;
    }
    controller.animateTo(
      0,
      duration: kLibraryScrollToTopScrollDuration,
      curve: Curves.easeOutCubic,
    );
  }

  void _syncSearchController(TextEditingController controller, String keyword) {
    if (controller.text == keyword) {
      return;
    }
    controller.value = TextEditingValue(
      text: keyword,
      selection: TextSelection.collapsed(offset: keyword.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_warmInactiveCatalogs) {
      ref.watch(libraryCatalogInactiveSubscriptionProvider);
    }

    // Intent 关键词变更时写回对应 Tab 输入框（清词 / 提交规范化后消除漂移）。
    ref.listen<LibraryQueryIntent>(libraryQueryIntentProvider, (
      LibraryQueryIntent? previous,
      LibraryQueryIntent next,
    ) {
      if (previous?.comicKeyword != next.comicKeyword) {
        _syncSearchController(_comicsSearchController, next.comicKeyword);
      }
      if (previous?.seriesKeyword != next.seriesKeyword) {
        _syncSearchController(_seriesSearchController, next.seriesKeyword);
      }
    });

    ref.listen<LibraryPageFacadeState>(libraryPageFacadeProvider, (
      LibraryPageFacadeState? previous,
      LibraryPageFacadeState next,
    ) {
      if (!libraryPageShouldScrollToTop(previous, next)) {
        return;
      }
      final bool displayTargetChanged =
          previous != null && previous.displayTarget != next.displayTarget;
      if (displayTargetChanged) {
        // 漫画↔系列：勿清封面视口（避免进入页首帧 inViewport=false 占位闪一下），
        // 已滚过的列表瞬时回顶。
        _jumpActiveToTop(next.displayTarget);
        return;
      }
      ref
          .read(coverViewportProvider(CoverViewportScopes.library).notifier)
          .clear();
      _scrollActiveToTop(next.displayTarget);
    });

    final bool librarySelection = ref.watch(
      catalogSelectionProvider.select(
        (CatalogSelectionState state) => state.isLibraryBrowseSelection,
      ),
    );
    final LibraryDisplayTarget target = ref.watch(
      libraryPageFacadeProvider.select(
        (LibraryPageFacadeState state) => state.displayTarget,
      ),
    );
    final bool mountComics =
        target == LibraryDisplayTarget.comics || _keepAlivePeerTab;
    final bool mountSeries =
        target == LibraryDisplayTarget.series || _keepAlivePeerTab;

    return PopScope(
      canPop: !librarySelection,
      onPopInvokedWithResult: (bool didPop, Object? result) =>
          _handlePopInvoked(ref, didPop, librarySelection),
      child: Scaffold(
        backgroundColor: labBrowseCanvasColor(M3ETheme.of(context).colorScheme),
        body: Stack(
          children: <Widget>[
            IndexedStack(
              index: target == LibraryDisplayTarget.comics ? 0 : 1,
              children: <Widget>[
                TickerMode(
                  enabled: target == LibraryDisplayTarget.comics,
                  child: mountComics
                      ? _LibraryTabScrollView(
                          scrollController: _comicsScrollController,
                          target: LibraryDisplayTarget.comics,
                          viewMode: _viewMode,
                          warmPeerCounts: _warmInactiveCatalogs,
                          searchController: _comicsSearchController,
                          onViewModeChanged: _handleViewModeChanged,
                        )
                      : const SizedBox.shrink(),
                ),
                TickerMode(
                  enabled: target == LibraryDisplayTarget.series,
                  child: mountSeries
                      ? _LibraryTabScrollView(
                          scrollController: _seriesScrollController,
                          target: LibraryDisplayTarget.series,
                          viewMode: _viewMode,
                          warmPeerCounts: _warmInactiveCatalogs,
                          searchController: _seriesSearchController,
                          onViewModeChanged: _handleViewModeChanged,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            ExpressiveLibraryScrollToTopButton(
              scrollController: _controllerFor(target),
              horizontalPadding: PageLayoutSpec.of(context).horizontalInset,
            ),
          ],
        ),
      ),
    );
  }

  void _handlePopInvoked(WidgetRef ref, bool didPop, bool librarySelection) {
    if (didPop || !librarySelection) {
      return;
    }
    ref.read(catalogSelectionProvider.notifier).exit();
  }

  void _handleViewModeChanged(CatalogViewMode mode) {
    setState(() => _viewMode = mode);
  }
}

class _LibraryTabScrollView extends ConsumerWidget {
  const _LibraryTabScrollView({
    required this.scrollController,
    required this.target,
    required this.viewMode,
    required this.warmPeerCounts,
    required this.searchController,
    required this.onViewModeChanged,
  });

  final ScrollController scrollController;
  final LibraryDisplayTarget target;
  final CatalogViewMode viewMode;
  final bool warmPeerCounts;
  final TextEditingController searchController;
  final ValueChanged<CatalogViewMode> onViewModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final WindowSizeClass sizeClass = layout.sizeClass;
    final double horizontal = layout.horizontalInset;
    final String keyword = ref.watch(
      libraryQueryIntentProvider.select(
        (LibraryQueryIntent intent) => switch (target) {
          LibraryDisplayTarget.comics => intent.comicKeyword,
          LibraryDisplayTarget.series => intent.seriesKeyword,
        },
      ),
    );
    final int? settledResultCount = switch (target) {
      LibraryDisplayTarget.comics =>
        ref.watch(libraryDisplayedComicCountProvider),
      LibraryDisplayTarget.series =>
        ref.watch(libraryDisplayedSeriesCountProvider),
    };
    final bool catalogPending = switch (target) {
      LibraryDisplayTarget.comics => catalogAsyncIsPending(
        ref.watch(libraryComicsCatalogControllerProvider),
      ),
      LibraryDisplayTarget.series => catalogAsyncIsPending(
        ref.watch(librarySeriesCatalogControllerProvider),
      ),
    };
    final bool hasSearchQuery = keyword.isNotEmpty;
    // 有关键词时：结算后才显示结果数（含 0）；重载中不闪旧全量。
    final String? matchCountLabel = !hasSearchQuery
        ? null
        : settledResultCount != null
        ? context.l10n.filterResultCount(settledResultCount)
        : catalogPending
        ? null
        : context.l10n.filterResultCount(0);

    return CustomScrollView(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverPersistentHeader(
          pinned: true,
          delegate: PageHeaderDelegate(
            layout: layout,
            child: const _LibraryModeHeader(),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            layout.headerToBodyGap,
            horizontal,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: _LibraryCatalogToolbarSlot(warmPeerCounts: warmPeerCounts),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            LibraryBrowsePageMetrics.catalogToolbarToViewModeSpacing(sizeClass),
            horizontal,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: AppDenseSearchBar(
                    controller: searchController,
                    hintText: context.l10n.librarySearchHint,
                    notifyOnChange: false,
                    matchCountLabel: matchCountLabel,
                    onChanged: (String value) {
                      // 仅清空时同步（清除钮 / 删空）；逐字输入不触发查询。
                      if (value.isEmpty) {
                        ref
                            .read(libraryPageFacadeProvider.notifier)
                            .clearActiveKeyword();
                      }
                    },
                    onSubmitted: (String value) {
                      ref
                          .read(libraryPageFacadeProvider.notifier)
                          .commitKeyword(value);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                CatalogViewModeButtonGroup(
                  mode: viewMode,
                  onModeChanged: onViewModeChanged,
                ),
              ],
            ),
          ),
        ),
        ..._LibraryCatalogSlivers.build(
          context,
          ref,
          target: target,
          viewMode: viewMode,
          horizontal: horizontal,
          headerToBodyGap: layout.headerToBodyGap,
          bottomInset: LibraryBrowsePageMetrics.scrollBottomInset(sizeClass),
        ),
      ],
    );
  }
}

/// 页头：选择态 / 库名 / 筛选旗标；不订阅阅读进度与网格内容。
class _LibraryModeHeader extends ConsumerWidget {
  const _LibraryModeHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool librarySelection = ref.watch(
      catalogSelectionProvider.select(
        (CatalogSelectionState state) => state.isLibraryBrowseSelection,
      ),
    );

    final Widget modeHeader = librarySelection
        ? LibrarySelectionHeader(
            onEditMetadata:
                (BuildContext context, WidgetRef ref, List<String> ids) =>
                    openComicMetadataEditorForIds(
                      context,
                      ref,
                      ids,
                      exitSelectionOnDone: true,
                    ),
            pageComicIds: () {
              final String keyword = ref.watch(
                libraryQueryIntentProvider.select(
                  (LibraryQueryIntent intent) => intent.comicKeyword,
                ),
              );
              final LibraryComicsCatalogState? catalog = stableCatalogSnapshot(
                ref.watch(libraryComicsCatalogControllerProvider),
                expectedFilterQuery: keyword,
                readFilterQuery: (LibraryComicsCatalogState state) =>
                    state.filterQuery,
              );
              return <String>[
                for (final ComicBrowseViewObject item
                    in catalog?.items ?? const <ComicBrowseViewObject>[])
                  item.comicId,
              ];
            }(),
          )
        : const _LibraryBrowsePageHeader();

    return ModeChromeTransition(
      switchKey: librarySelection,
      reverse: !librarySelection,
      child: modeHeader,
    );
  }
}

class _LibraryBrowsePageHeader extends ConsumerWidget {
  const _LibraryBrowsePageHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LibraryPageFacadeState facade = ref.watch(libraryPageFacadeProvider);
    final LibraryPageFacadeNotifier facadeNotifier = ref.read(
      libraryPageFacadeProvider.notifier,
    );
    final String? browseLibraryId = ref.watch(browseLibraryIdProvider);
    final String? libraryName = ref.watch(
      librariesStateProvider.select((AsyncValue<LibrariesState> async) {
        if (browseLibraryId == null) {
          return null;
        }
        final LibrariesState? state = async.asData?.value;
        final LocalLibrary? library = state?.findById(browseLibraryId);
        return library == null ? null : localLibraryDisplayName(library);
      }),
    );
    final bool scanning = ref.watch(
      libraryScanActivityStateProvider.select(
        (LibraryScanActivityState state) => state.running,
      ),
    );
    final LibraryDisplayTarget target = facade.displayTarget;

    return LibraryPageHeader(
      title: libraryName,
      filterSortActive: facade.isFilterSortCustomized,
      pageSize: target == LibraryDisplayTarget.comics
          ? facade.comicsPageSize
          : facade.seriesPageSize,
      onPageSizeChanged: facadeNotifier.setPageSize,
      onFilterSort: () => LibraryFilterSortSheet.show(context),
      overflowMenuEntries: buildLibraryOverflowEntries(
        context: context,
        ref: ref,
        scanning: scanning,
        showSelectionEntry: target == LibraryDisplayTarget.comics,
      ),
    );
  }
}

/// 工具栏：订阅 Tab 目标；非活跃侧计数可延后到 [warmPeerCounts]。
class _LibraryCatalogToolbarSlot extends ConsumerWidget {
  const _LibraryCatalogToolbarSlot({required this.warmPeerCounts});

  final bool warmPeerCounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LibraryDisplayTarget target = ref.watch(
      libraryPageFacadeProvider.select(
        (LibraryPageFacadeState state) => state.displayTarget,
      ),
    );
    final int comicCount =
        target == LibraryDisplayTarget.comics || warmPeerCounts
        ? (ref.watch(libraryDisplayedComicCountProvider) ?? 0)
        : 0;
    final int seriesCount =
        target == LibraryDisplayTarget.series || warmPeerCounts
        ? (ref.watch(libraryDisplayedSeriesCountProvider) ?? 0)
        : 0;

    return LibraryCatalogToolbar(
      displayTarget: target,
      comicCount: comicCount,
      seriesCount: seriesCount,
      onDisplayTargetChanged: ref
          .read(libraryPageFacadeProvider.notifier)
          .selectDisplayTarget,
    );
  }
}

/// 目录 + 分页 sliver 工厂（按当前 Tab 目标只构建一侧内容树）。
abstract final class _LibraryCatalogSlivers {
  static List<Widget> build(
    BuildContext context,
    WidgetRef ref, {
    required LibraryDisplayTarget target,
    required CatalogViewMode viewMode,
    required double horizontal,
    required double headerToBodyGap,
    required double bottomInset,
  }) {
    // 各 Tab 只订阅本侧 catalog；非活跃侧由首帧后的 inactive subscription /
    // IndexedStack peer mount 预热，避免首屏双 fetch。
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
        ? stableCatalogSnapshot(
            comicsAsync,
            expectedFilterQuery: keyword,
            readFilterQuery: (LibraryComicsCatalogState state) =>
                state.filterQuery,
          )
        : null;
    final LibrarySeriesCatalogState? seriesCatalog =
        target == LibraryDisplayTarget.series
        ? stableCatalogSnapshot(
            seriesAsync,
            expectedFilterQuery: keyword,
            readFilterQuery: (LibrarySeriesCatalogState state) =>
                state.filterQuery,
          )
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

    return <Widget>[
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
    ];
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
    // Roughly mid-content: short vertical padding parked the spinner under the
    // search bar; avoid SliverFillRemaining here (sibling bottom inset follows).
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
