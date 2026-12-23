import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_comics_grid.dart';
import 'package:flutter/material.dart';
import 'package:hentai_library/shared/domain/models/value_objects/author_ref.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/shared/ui/catalog/selection/library_selection_header.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_view_object.dart';
import 'package:hentai_library/shared/presentation/providers/series_slot_providers.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_comics_section.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_intro_section.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_page_header.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_reorder_mode_notifier.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

export 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_view_object.dart';

/// 系列详情页 Lab：粘滞页头 + 可滚动简介与漫画网格。
///
/// [entry.comics] 仅为当前页；页码、页大小与总页数由调用方通过受控参数提供。
class SeriesDetailLayout extends ConsumerStatefulWidget {
  const SeriesDetailLayout({
    super.key,
    required this.seriesId,
    required this.entry,
    required this.page,
    required this.pageSize,
    required this.totalPages,
    required this.onPageChanged,
    this.onBack,
    this.onEdit,
    this.moreMenuEntries,
    this.onMetadataChipTap,
    this.onComicTap,
    this.onOpenComic,
    this.onReorder,
    this.saving = false,
    this.loading = false,
    this.error,
    this.onRetry,
    this.onAuthorTap,
    this.scrollController,
    this.onPageSizeChanged,
  });

  final String seriesId;
  final SeriesDetailViewObject entry;
  final VoidCallback? onBack;
  final VoidCallback? onEdit;
  final List<M3EMenuNode>? moreMenuEntries;
  final ValueChanged<String>? onMetadataChipTap;
  final ValueChanged<int>? onComicTap;
  final ValueChanged<String>? onOpenComic;
  final ReorderCallback? onReorder;
  final bool saving;
  final bool loading;
  final String? error;
  final VoidCallback? onRetry;

  /// 作者 chip 点击（生产：打开作者详情）；为空时作者 chip 走 [onMetadataChipTap]。
  final ValueChanged<AuthorRef>? onAuthorTap;
  final ScrollController? scrollController;

  final int page;
  final int pageSize;
  final int totalPages;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int>? onPageSizeChanged;

  @override
  ConsumerState<SeriesDetailLayout> createState() => _SeriesDetailPageState();
}

class _SeriesDetailPageState extends ConsumerState<SeriesDetailLayout> {
  final GlobalKey _comicsSectionKey = GlobalKey();
  late final ScrollController _scrollController;
  late final bool _ownsScrollController;

  @override
  void initState() {
    super.initState();
    _ownsScrollController = widget.scrollController == null;
    _scrollController = widget.scrollController ?? ScrollController();
  }

  @override
  void dispose() {
    if (_ownsScrollController) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  VoidCallback _resolveVoid(VoidCallback? handler) => handler ?? () {};

  List<M3EMenuNode> _resolveMoreMenu(AppLocalizations l10n) {
    if (widget.moreMenuEntries != null) {
      return widget.moreMenuEntries!;
    }
    return <M3EMenuNode>[
      M3EMenuEntry(
        label: l10n.refreshMetadata,
        leading: const Icon(Symbols.refresh),
        onPressed: () {},
      ),
      M3EMenuEntry(
        label: l10n.catalogSelectionEnter,
        leading: const Icon(Symbols.check_box),
        onPressed: () {},
      ),
      M3EMenuEntry(
        label: l10n.comicDetailShowInExplorer,
        leading: const Icon(Symbols.folder_open),
        onPressed: () {},
      ),
    ];
  }

  void _scrollToComicsSection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final BuildContext? target = _comicsSectionKey.currentContext;
      if (!mounted || target == null) {
        return;
      }
      Scrollable.ensureVisible(
        target,
        duration: reduceMotionOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0,
      );
    });
  }

  bool get _locked =>
      widget.saving ||
      widget.loading ||
      ref.read(seriesReorderModeProvider).isActiveFor(widget.seriesId);

  void _setPage(int page) {
    if (_locked) return;
    final int target = page.clamp(1, widget.totalPages);
    widget.onPageChanged(target);
    _scrollToComicsSection();
  }

  void _setPageSize(int size) {
    if (_locked) return;
    widget.onPageSizeChanged?.call(size);
    _scrollToComicsSection();
  }

  void _handlePopInvoked({
    required bool didPop,
    required bool seriesSelection,
    required bool seriesReorder,
  }) {
    if (didPop) {
      return;
    }
    if (seriesReorder) {
      ref.read(seriesReorderModeProvider.notifier).exit();
      return;
    }
    if (seriesSelection) {
      ref.read(catalogSelectionProvider.notifier).exit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final double horizontalPadding = layout.horizontalInset;
    final double introTop = layout.headerToBodyGap;

    // 只订阅选择模式布尔，避免勾选 selectedIds 重建简介与整页壳。
    final bool seriesSelection = ref.watch(
      catalogSelectionProvider.select(
        (CatalogSelectionState state) => state.isSeriesDetailSelection,
      ),
    );
    final bool seriesReorder = ref.watch(
      seriesReorderModeProvider.select(
        (SeriesReorderModeState state) => state.isActiveFor(widget.seriesId),
      ),
    );
    final List<String> pageComicIds = <String>[
      for (final SeriesDetailComicItem item in widget.entry.comics)
        if (item.comic != null) item.comic!.comicId,
    ];

    final bool canReorder =
        widget.onReorder != null &&
        !seriesSelection &&
        !widget.saving &&
        !widget.loading &&
        widget.error == null &&
        pageComicIds.length >= 2 &&
        pageComicIds.length == widget.entry.comics.length &&
        pageComicIds.every((id) => id.trim().isNotEmpty) &&
        pageComicIds.toSet().length == pageComicIds.length;
    void enter() {
      if (mounted && !_locked) {
        ref.read(seriesReorderModeProvider.notifier).enter(widget.seriesId);
      }
    }

    void exit() {
      if (mounted &&
          ref.read(seriesReorderModeProvider).isActiveFor(widget.seriesId)) {
        ref.read(seriesReorderModeProvider.notifier).exit();
      }
    }

    void move(int from, int to) {
      if (!mounted ||
          !canReorder ||
          !ref.read(seriesReorderModeProvider).isActiveFor(widget.seriesId)) {
        return;
      }
      widget.onReorder!(from, to);
      exit();
    }

    final bool locked = widget.saving || seriesReorder;
    final Widget modeHeader = locked || widget.error != null
        ? ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: PinnedToolbarChromeMetrics.toolbarRowHeight,
            ),
            child: Row(
              children: [
                DetailHeaderBackButton(
                  onBack: seriesReorder ? exit : widget.onBack,
                ),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      widget.error ??
                          (widget.saving
                              ? l10n.seriesReorderSaving
                              : l10n.seriesReorderActive),
                      style: M3ETheme.of(context).typeScale.labelLarge.copyWith(
                        color: widget.error == null
                            ? scheme.primary
                            : scheme.error,
                      ),
                    ),
                  ),
                ),
                if (widget.error != null)
                  M3EButton(
                    style: M3EButtonStyle.text,
                    label: Text(l10n.commonRetry),
                    onPressed: widget.onRetry,
                  )
                else if (seriesReorder)
                  M3EIconButton(
                    icon: const Icon(Icons.close),
                    tooltip: l10n.seriesReorderExit,
                    semanticLabel: l10n.seriesReorderExit,
                    onPressed: exit,
                  ),
              ],
            ),
          )
        : seriesSelection
        ? LibrarySelectionHeader(
            pageComicIds: pageComicIds,
            onEditMetadata: ref.watch(seriesMemberSelectionActionsSlotProvider),
          )
        : SeriesDetailPageHeader(
            onBack: _resolveVoid(widget.onBack),
            onEdit: _resolveVoid(widget.onEdit),
            moreMenuEntries: [
              if (canReorder)
                M3EMenuEntry(
                  label: l10n.seriesReorderEnter,
                  leading: const Icon(Symbols.swap_vert),
                  onPressed: enter,
                ),
              ..._resolveMoreMenu(l10n),
            ],
            pageSize: widget.pageSize,
            onPageSizeChanged: _setPageSize,
          );

    final Object switchKey = seriesSelection ? 'selection' : 'browse';
    final Widget header = ModeChromeTransition(
      switchKey: switchKey,
      reverse: !seriesSelection,
      child: modeHeader,
    );

    return PopScope(
      canPop: !seriesSelection && !seriesReorder,
      onPopInvokedWithResult: (bool didPop, Object? result) =>
          _handlePopInvoked(
            didPop: didPop,
            seriesSelection: seriesSelection,
            seriesReorder: seriesReorder,
          ),
      child: ColoredBox(
        color: labBrowseCanvasColor(scheme),
        child: Stack(
          children: <Widget>[
            CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                if (locked || widget.error != null)
                  PinnedHeaderSliver(
                    child: PageHeaderChrome(layout: layout, child: modeHeader),
                  )
                else
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: PageHeaderDelegate(layout: layout, child: header),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    introTop,
                    horizontalPadding,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: SeriesDetailIntroSection(
                      entry: widget.entry,
                      onMetadataChipTap: widget.onMetadataChipTap ?? (_) {},
                      onAuthorTap: widget.onAuthorTap,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  sliver: SeriesDetailComicsSection(
                    gridSectionKey: _comicsSectionKey,
                    grid: SeriesDetailComicsGrid(
                      seriesId: widget.seriesId,
                      items: widget.entry.comics,
                      locked: locked,
                      onEnter: canReorder && !seriesReorder ? enter : null,
                      active: seriesReorder,
                      onExit: exit,
                      onReorder: canReorder ? move : null,
                      showEmpty: !widget.loading && widget.error == null,
                      onOpenComic: widget.onOpenComic,
                      onComicTap: (int local) => widget.onComicTap?.call(
                        (widget.page - 1) * widget.pageSize + local,
                      ),
                    ),
                    page: widget.page,
                    totalPages: widget.totalPages,
                    paginationEnabled:
                        !locked && !widget.loading && widget.error == null,
                    onPageChanged: _setPage,
                  ),
                ),
                if (widget.loading && !widget.saving)
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
              ],
            ),
            ExpressiveLibraryScrollToTopButton(
              scrollController: _scrollController,
              horizontalPadding: horizontalPadding,
            ),
          ],
        ),
      ),
    );
  }
}
