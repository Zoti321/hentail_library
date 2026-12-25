import 'package:eromi/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:flutter/material.dart';
import 'package:eromi/shared/application/product_ui_flags.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/public/providers/comic_cover_providers.dart';
import 'package:eromi/features/comic/public/ui/comic_catalog_selection_actions.dart';
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:eromi/features/library_browse/presentation/browse/patterns/library/library_catalog_toolbar.dart';
import 'package:eromi/features/library_browse/presentation/browse/patterns/library/library_page_header.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_inactive_subscription.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_catalog_content.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_filter_sort_sheet.dart';
import 'package:eromi/features/comic_collection/public.dart';
import 'package:eromi/features/publication_date_recognition/public/widgets.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_overflow_entries.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:eromi/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:eromi/shared/ui/catalog/selection/library_selection_header.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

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
  final TextEditingController _comicsSearchController = TextEditingController();
  final TextEditingController _seriesSearchController = TextEditingController();
  final FocusNode _comicsSearchFocus = FocusNode(debugLabel: 'comicsSearch');
  final FocusNode _seriesSearchFocus = FocusNode(debugLabel: 'seriesSearch');
  CatalogViewMode _viewMode = CatalogViewMode.grid;

  /// 首帧后再挂非活跃 Tab / 预热其 catalog，避免与活跃 Tab 抢首屏。
  bool _keepAlivePeerTab = false;
  bool _warmInactiveCatalogs = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      libraryQueryIntentProvider,
      _syncSearchFields,
      fireImmediately: true,
    );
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
    _comicsSearchFocus.dispose();
    _seriesSearchFocus.dispose();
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
      duration: LibraryBrowsePageMetrics.scrollToTopScrollDuration,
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

  void _syncSearchFields(
    LibraryQueryIntent? previous,
    LibraryQueryIntent next,
  ) {
    final entered = previous == null || previous.libraryId != next.libraryId;
    if (entered || previous.comicKeyword != next.comicKeyword) {
      _syncSearchController(_comicsSearchController, next.comicKeyword);
    }
    if (entered || previous.seriesKeyword != next.seriesKeyword) {
      _syncSearchController(_seriesSearchController, next.seriesKeyword);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_warmInactiveCatalogs) {
      ref.watch(libraryCatalogInactiveSubscriptionProvider);
    }

    // Capture before listen: callback must not touch WidgetRef during unmount.
    final CoverViewport coverViewport = ref.read(
      coverViewportProvider(CoverViewportScopes.library).notifier,
    );
    ref.listen<LibraryPageFacadeState>(libraryPageFacadeProvider, (
      LibraryPageFacadeState? previous,
      LibraryPageFacadeState next,
    ) {
      if (!mounted) {
        return;
      }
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
      coverViewport.clear();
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

    return PageSearchShortcut(
      focusNode: target == LibraryDisplayTarget.comics
          ? _comicsSearchFocus
          : _seriesSearchFocus,
      child: PopScope(
        canPop: !librarySelection,
        onPopInvokedWithResult: (bool didPop, Object? result) =>
            _handlePopInvoked(ref, didPop, librarySelection),
        child: Scaffold(
          backgroundColor: labBrowseCanvasColor(
            M3ETheme.of(context).colorScheme,
          ),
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
                            searchFocusNode: _comicsSearchFocus,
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
                            searchFocusNode: _seriesSearchFocus,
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

class _LibraryTabScrollView extends ConsumerStatefulWidget {
  const _LibraryTabScrollView({
    required this.scrollController,
    required this.target,
    required this.viewMode,
    required this.warmPeerCounts,
    required this.searchController,
    required this.searchFocusNode,
    required this.onViewModeChanged,
  });

  final ScrollController scrollController;
  final LibraryDisplayTarget target;
  final CatalogViewMode viewMode;
  final bool warmPeerCounts;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<CatalogViewMode> onViewModeChanged;

  @override
  ConsumerState<_LibraryTabScrollView> createState() =>
      _LibraryTabScrollViewState();
}

class _LibraryTabScrollViewState extends ConsumerState<_LibraryTabScrollView> {
  void _handleSearchChanged(String value) {
    if (value.isEmpty &&
        ref.read(libraryQueryIntentProvider).displayTarget == widget.target) {
      ref.read(libraryPageFacadeProvider.notifier).clearActiveKeyword();
    }
  }

  void _handleSearchSubmitted(String value) {
    ref.read(libraryPageFacadeProvider.notifier).commitKeyword(value);
  }

  @override
  Widget build(BuildContext context) {
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final WindowSizeClass sizeClass = layout.sizeClass;
    final double horizontal = layout.horizontalInset;
    final String keyword = ref.watch(
      libraryQueryIntentProvider.select(
        (LibraryQueryIntent intent) => switch (widget.target) {
          LibraryDisplayTarget.comics => intent.comicKeyword,
          LibraryDisplayTarget.series => intent.seriesKeyword,
        },
      ),
    );
    final int? settledResultCount = switch (widget.target) {
      LibraryDisplayTarget.comics => ref.watch(
        libraryDisplayedComicCountProvider,
      ),
      LibraryDisplayTarget.series => ref.watch(
        libraryDisplayedSeriesCountProvider,
      ),
    };
    final String? matchCountLabel =
        keyword.isEmpty || settledResultCount == null
        ? null
        : context.l10n.filterResultCount(settledResultCount);
    return CustomScrollView(
      controller: widget.scrollController,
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
            child: _LibraryCatalogToolbarSlot(
              warmPeerCounts: widget.warmPeerCounts,
            ),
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
                    controller: widget.searchController,
                    focusNode: widget.searchFocusNode,
                    hintText: context.l10n.librarySearchHint,
                    notifyOnChange: false,
                    matchCountLabel: matchCountLabel,
                    onChanged: _handleSearchChanged,
                    onSubmitted: _handleSearchSubmitted,
                  ),
                ),
                const SizedBox(width: 12),
                CatalogViewModeButtonGroup(
                  mode: widget.viewMode,
                  onModeChanged: widget.onViewModeChanged,
                ),
              ],
            ),
          ),
        ),
        LibraryCatalogContent(
          target: widget.target,
          viewMode: widget.viewMode,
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

    final String? browseLibraryId = ref.watch(browseLibraryIdProvider);
    final bool comicLibrary = ref.watch(
      librariesStateProvider.select((AsyncValue<LibrariesState> async) {
        if (browseLibraryId == null) {
          return false;
        }
        final LocalLibrary? library = async.asData?.value.findById(
          browseLibraryId,
        );
        return library != null && isComicLibrary(library);
      }),
    );
    final LibraryDisplayTarget target = ref.watch(
      libraryPageFacadeProvider.select(
        (LibraryPageFacadeState state) => state.displayTarget,
      ),
    );

    final Widget modeHeader = librarySelection
        ? LibrarySelectionHeader(
            onRecognizePublicationDate:
                comicLibrary &&
                    target == LibraryDisplayTarget.comics &&
                    browseLibraryId != null
                ? (context, ref, ids) async {
                    final library = ref
                        .read(librariesStateProvider)
                        .asData
                        ?.value
                        .findById(browseLibraryId);
                    await openPublicationDateRecognition(
                      context: context,
                      ref: ref,
                      libraryId: browseLibraryId,
                      comicIds: ids,
                      supported: library != null && isLocalLibrary(library),
                    );
                    if (context.mounted) {
                      ref.read(catalogSelectionProvider.notifier).exit();
                    }
                  }
                : null,
            onEditMetadata:
                (BuildContext context, WidgetRef ref, List<String> ids) =>
                    openComicMetadataEditorForIds(
                      context,
                      ref,
                      ids,
                      exitSelectionOnDone: true,
                    ),
            onAddToCollection:
                kComicCollectionUiEnabled &&
                    comicLibrary &&
                    target == LibraryDisplayTarget.comics &&
                    browseLibraryId != null
                ? (BuildContext context, WidgetRef ref, List<String> ids) =>
                      openAddComicsToComicCollectionFlow(
                        context: context,
                        ref: ref,
                        libraryId: browseLibraryId,
                        comicIds: ids,
                      )
                : null,
            pageComicIds: () {
              final LibraryComicsCatalogState? catalog = ref.watch(
                libraryVisibleComicsProvider,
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
    final sync = ref.watch(
      librarySyncStateProvider.select(
        (state) => (
          running: state.running,
          status: state.activity.statusFor(browseLibraryId),
          all: state.targetLibraryId == null,
        ),
      ),
    );
    final LibraryDisplayTarget target = facade.displayTarget;

    final filterCount = ref.watch(libraryFilterCountProvider(target));
    return LibraryPageHeader(
      title: libraryName,
      filterSortActive: filterCount > 0,
      filterCount: filterCount,
      pageSize: target == LibraryDisplayTarget.comics
          ? facade.comicsPageSize
          : facade.seriesPageSize,
      onPageSizeChanged: facadeNotifier.setPageSize,
      onFilterSort: () => LibraryFilterSortSheet.show(context),
      overflowMenuEntries: buildLibraryOverflowEntries(
        context: context,
        ref: ref,
        sync: sync,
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
    final int? comicCount =
        target == LibraryDisplayTarget.comics || warmPeerCounts
        ? ref.watch(libraryDisplayedComicCountProvider)
        : 0;
    final int? seriesCount =
        target == LibraryDisplayTarget.series || warmPeerCounts
        ? ref.watch(libraryDisplayedSeriesCountProvider)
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
