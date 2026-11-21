import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/features/series/presentation/providers/series_reorder_providers.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_comics_catalog_controller.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_reorder_mode_notifier.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_view_object.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/app_exception.dart';
import 'package:hentai_library/shared/presentation/providers/series_slot_providers.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/slots/series_slots.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 系列内漫画网格（复用书库 [CatalogGridSliver] / 重排态 [ReorderableCatalogGridSliver]）。
class SeriesDetailComicsGrid extends ConsumerStatefulWidget {
  const SeriesDetailComicsGrid({
    super.key,
    required this.seriesId,
    required this.page,
    required this.pageSize,
    required this.items,
    this.onComicTap,
  });

  final String seriesId;
  final int page;
  final int pageSize;
  final List<SeriesDetailComicItem> items;
  final ValueChanged<int>? onComicTap;

  @override
  ConsumerState<SeriesDetailComicsGrid> createState() =>
      _SeriesDetailComicsGridState();
}

class _SeriesDetailComicsGridState
    extends ConsumerState<SeriesDetailComicsGrid> {
  late List<SeriesDetailComicItem> _items;
  bool _persisting = false;

  @override
  void initState() {
    super.initState();
    _items = List<SeriesDetailComicItem>.of(widget.items);
  }

  @override
  void didUpdateWidget(covariant SeriesDetailComicsGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_persisting && !identical(oldWidget.items, widget.items)) {
      _items = List<SeriesDetailComicItem>.of(widget.items);
    }
  }

  void _handleTap({
    required bool selectionActive,
    required String? comicId,
    required CatalogSelectionNotifier selectionNotifier,
    required int index,
  }) {
    if (selectionActive) {
      if (comicId != null) {
        selectionNotifier.toggle(comicId);
      }
      return;
    }
    widget.onComicTap?.call(index);
  }

  Future<void> _onReorder(int oldIndex, int newIndex) async {
    if (_persisting || _items.length < 2) {
      return;
    }
    final List<SeriesDetailComicItem> previous =
        List<SeriesDetailComicItem>.of(_items);
    final List<SeriesDetailComicItem> next = applyReorder(
      _items,
      oldIndex,
      newIndex,
    );
    if (identical(next, _items) || _listEq(next, _items)) {
      return;
    }
    setState(() {
      _items = next;
      _persisting = true;
    });

    final List<String> pageIds = <String>[
      for (final SeriesDetailComicItem item in previous)
        if (item.comic != null) item.comic!.comicId,
    ];

    try {
      final bool ok = await ref.read(reorderSeriesPageItemsUseCaseProvider)(
        seriesId: widget.seriesId,
        page: widget.page,
        pageSize: widget.pageSize,
        pageComicIds: pageIds,
        oldIndex: oldIndex,
        newIndex: newIndex,
      );
      if (!mounted) {
        return;
      }
      if (!ok) {
        setState(() {
          _items = previous;
          _persisting = false;
        });
        return;
      }
      ref
          .read(
            seriesDetailComicsCatalogControllerProvider(
              widget.seriesId,
            ).notifier,
          )
          .refresh();
      setState(() => _persisting = false);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _items = previous;
        _persisting = false;
      });
      if (error is AppException) {
        showErrorSnackbar(context, error);
      } else {
        showErrorSnackbar(
          context,
          AppException(context.l10n.seriesReorderPersistFailed, cause: error),
        );
      }
    }
  }

  Widget _buildCard({
    required BuildContext context,
    required SeriesDetailComicItem item,
    required int index,
    required bool selectionActive,
    required bool reorderActive,
    required CatalogSelectionState selection,
    required CatalogSelectionNotifier selectionNotifier,
    required SeriesMemberCardSlot? cardSlot,
    required AppLocalizations l10n,
    required M3EColorScheme scheme,
  }) {
    final String? subtitle = item.pageCount == null
        ? null
        : l10n.comicDetailPageCount(item.pageCount!);
    final Comic? comic = item.comic;
    final String? comicId = comic?.comicId;

    Widget cover = item.cover ??
        ColoredBox(
          color: scheme.surfaceContainerHigh,
          child: Icon(Icons.image_outlined, color: scheme.onSurfaceVariant),
        );
    if (reorderActive) {
      cover = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          cover,
          Positioned(
            left: kComicCardSelectionInset,
            top: kComicCardSelectionInset,
            child: Material(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  LucideIcons.gripVertical,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      );
    }

    final Widget card = ComicCard(
      title: item.title,
      subtitle: subtitle,
      readProgress: item.readProgress,
      cover: cover,
      selectionMode: selectionActive,
      selected: comicId != null && selection.selectedIds.contains(comicId),
      onSelectionChanged: comicId == null || reorderActive
          ? null
          : (_) => selectionNotifier.toggle(comicId),
      onTap: reorderActive
          ? null
          : () => _handleTap(
              selectionActive: selectionActive,
              comicId: comicId,
              selectionNotifier: selectionNotifier,
              index: index,
            ),
    );

    final SeriesMemberCardSlot? slot = cardSlot;
    if (comic == null || slot == null || reorderActive) {
      return KeyedSubtree(
        key: ValueKey<String>(comicId ?? 'idx-$index'),
        child: card,
      );
    }
    return KeyedSubtree(
      key: ValueKey<String>(comic.comicId),
      child: slot((
        comicId: comic.comicId,
        title: item.title,
        pageCount: item.pageCount,
        path: comic.path,
      ), card),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final CatalogSelectionState selection = ref.watch(catalogSelectionProvider);
    final bool selectionActive = selection.isSeriesDetailSelection;
    final CatalogSelectionNotifier selectionNotifier = ref.read(
      catalogSelectionProvider.notifier,
    );
    final bool reorderActive = ref.watch(
      seriesReorderModeProvider.select(
        (SeriesReorderModeState s) => s.isActiveFor(widget.seriesId),
      ),
    );
    final SeriesMemberCardSlot? cardSlot =
        !selectionActive &&
            !reorderActive &&
            _items.any((SeriesDetailComicItem i) => i.comic != null)
        ? ref.watch(seriesMemberCardSlotProvider)
        : null;

    if (_items.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              l10n.seriesDetailNoComics,
              style: M3ETheme.of(
                context,
              ).typeScale.bodySmall.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }

    Widget itemBuilder(
      BuildContext context,
      int index,
      CatalogGridLayout layout,
    ) {
      return _buildCard(
        context: context,
        item: _items[index],
        index: index,
        selectionActive: selectionActive,
        reorderActive: reorderActive,
        selection: selection,
        selectionNotifier: selectionNotifier,
        cardSlot: cardSlot,
        l10n: l10n,
        scheme: scheme,
      );
    }

    if (reorderActive || !selectionActive) {
      return ReorderableCatalogGridSliver(
        horizontalMargin: 0,
        itemCount: _items.length,
        enabled: reorderActive && !_persisting,
        onEnterReorderMode: selectionActive
            ? null
            : () => ref
                  .read(seriesReorderModeProvider.notifier)
                  .enter(widget.seriesId),
        onReorder: _onReorder,
        itemKeyOf: (int index) =>
            _items[index].comic?.comicId ?? 'idx-$index',
        itemBuilder: itemBuilder,
      );
    }

    return CatalogGridSliver(
      horizontalMargin: 0,
      itemCount: _items.length,
      itemBuilder: itemBuilder,
    );
  }
}

bool _listEq(List<SeriesDetailComicItem> a, List<SeriesDetailComicItem> b) {
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    final String? ai = a[i].comic?.comicId;
    final String? bi = b[i].comic?.comicId;
    if (ai != bi) {
      return false;
    }
  }
  return true;
}
