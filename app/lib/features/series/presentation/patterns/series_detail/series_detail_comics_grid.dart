import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_view_object.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/presentation/providers/series_slot_providers.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/slots/series_slots.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 系列内漫画网格（复用书库 [CatalogGridSliver] / 重排态 [ReorderableCatalogGridSliver]）。
class SeriesDetailComicsGrid extends ConsumerWidget {
  const SeriesDetailComicsGrid({
    super.key,
    required this.seriesId,
    required this.items,
    required this.locked,
    required this.onReorder,
    required this.onEnter,
    required this.onExit,
    required this.active,
    required this.onComicTap,
    required this.onOpenComic,
    required this.showEmpty,
  });
  final String seriesId;
  final List<SeriesDetailComicItem> items;
  final bool locked;
  final bool showEmpty;
  final ReorderCallback? onReorder;
  final VoidCallback? onEnter;
  final VoidCallback onExit;
  final bool active;
  final ValueChanged<int>? onComicTap;
  final ValueChanged<String>? onOpenComic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final selection = ref.watch(catalogSelectionProvider);
    final bool selectionActive = selection.isSeriesDetailSelection && !locked;
    final selectionNotifier = ref.read(catalogSelectionProvider.notifier);
    final bool hasComics = items.any((i) => i.comic != null);
    final cardSlot = hasComics ? ref.watch(seriesMemberCardSlotProvider) : null;
    final coverSlot = hasComics
        ? ref.watch(seriesMemberCoverSlotProvider)
        : null;
    if (items.isEmpty && !showEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    if (items.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              l10n.seriesDetailNoComics,
              style: M3ETheme.of(context).typeScale.bodySmall
                  .copyWith(color: scheme.onSurfaceVariant),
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
      return _SeriesComicCard(
        seriesId: seriesId,
        item: items[index],
        index: index,
        selectionActive: selectionActive,
        reorderActive: locked,
        onEarlier: !active || onReorder == null || index == 0
            ? null
            : () => onReorder!(index, index - 1),
        onLater: !active || onReorder == null || index == items.length - 1
            ? null
            : () => onReorder!(index, index + 2),
        selection: selection,
        selectionNotifier: selectionNotifier,
        cardSlot: selectionActive ? null : cardSlot,
        coverSlot: coverSlot,
        l10n: l10n,
        scheme: scheme,
        onComicTap: onComicTap,
        onOpenComic: onOpenComic,
      );
    }

    final bool unique =
        items.map((item) => item.comic?.comicId).toSet().length == items.length;
    return ReorderableCatalogGridSliver(
      horizontalMargin: 0,
      itemCount: items.length,
      enabled: active && onReorder != null,
      onEnterReorderMode: onEnter,
      onDragSessionEnded: onExit,
      onReorder: onReorder ?? (_, _) {},
      itemKeyOf: (int index) =>
          unique ? items[index].comic?.comicId ?? index : index,
      itemBuilder: itemBuilder,
    );
  }
}

class _SeriesComicCard extends StatelessWidget {
  const _SeriesComicCard({
    required this.seriesId,
    required this.item,
    required this.index,
    required this.selectionActive,
    required this.reorderActive,
    required this.selection,
    required this.selectionNotifier,
    required this.cardSlot,
    required this.coverSlot,
    required this.l10n,
    required this.scheme,
    required this.onComicTap,
    required this.onOpenComic,
    required this.onEarlier,
    required this.onLater,
  });

  final String seriesId;
  final SeriesDetailComicItem item;
  final int index;
  final bool selectionActive;
  final bool reorderActive;
  final CatalogSelectionState selection;
  final CatalogSelectionNotifier selectionNotifier;
  final SeriesMemberCardSlot? cardSlot;
  final SeriesMemberCoverSlot? coverSlot;
  final AppLocalizations l10n;
  final M3EColorScheme scheme;
  final ValueChanged<int>? onComicTap;

  final ValueChanged<String>? onOpenComic;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;

  void _handleTap(String? comicId) {
    if (selectionActive) {
      if (comicId != null) {
        selectionNotifier.toggle(comicId);
      }
      return;
    }
    if (comicId != null && onOpenComic != null) {
      onOpenComic!(comicId);
    } else {
      onComicTap?.call(index);
    }
  }

  void _toggleSelection(String comicId, bool _) {
    selectionNotifier.toggle(comicId);
  }

  @override
  Widget build(BuildContext context) {
    final String? subtitle = item.pageCount == null
        ? null
        : l10n.comicDetailPageCount(item.pageCount!);
    final Comic? comic = item.comic;
    final String? comicId = comic?.comicId;
    final bool dragProxy = ReorderableCatalogDragProxyScope.maybeOf(context);
    final Widget cover = _SeriesComicCover(
      seriesId: seriesId,
      item: item,
      index: index,
      coverSlot: coverSlot,
      scheme: scheme,
    );
    final Widget card = ComicCard(
      title: item.title,
      subtitle: subtitle,
      readProgress: item.readProgress,
      cover: cover,
      visualState: dragProxy ? ComicCardVisualState.dragged : null,
      selectionMode: selectionActive,
      selected: comicId != null && selection.selectedIds.contains(comicId),
      onSelectionChanged: comicId == null || reorderActive
          ? null
          : (bool selected) => _toggleSelection(comicId, selected),
      onTap: reorderActive ? null : () => _handleTap(comicId),
    );

    final slot = cardSlot;
    final wrapped = comic == null || slot == null
        ? card
        : slot((
            comicId: comic.comicId,
            title: item.title,
            pageCount: item.pageCount,
            path: comic.path,
          ), card);
    final bool movable = !dragProxy && (onEarlier != null || onLater != null);
    final bool blockSlot = reorderActive || dragProxy;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
            ?onEarlier,
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true):
            ?onLater,
      },
      child: Focus(
        canRequestFocus: movable,
        child: Semantics(
          container: true,
          label: movable ? item.title : null,
          customSemanticsActions: {
            CustomSemanticsAction(label: l10n.seriesReorderEarlier): ?onEarlier,
            CustomSemanticsAction(label: l10n.seriesReorderLater): ?onLater,
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: blockSlot,
                child: IgnorePointer(ignoring: blockSlot, child: wrapped),
              ),
              if (movable)
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: ReorderExclude(
                    child: Material(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(
                        M3ETheme.of(context).spacing.md,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          M3EIconButton(
                            icon: const Icon(Icons.arrow_back),
                            tooltip: l10n.seriesReorderEarlier,
                            semanticLabel: l10n.seriesReorderEarlier,
                            onPressed: onEarlier,
                          ),
                          M3EIconButton(
                            icon: const Icon(Icons.arrow_forward),
                            tooltip: l10n.seriesReorderLater,
                            semanticLabel: l10n.seriesReorderLater,
                            onPressed: onLater,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeriesComicCover extends StatelessWidget {
  const _SeriesComicCover({
    required this.seriesId,
    required this.item,
    required this.index,
    required this.coverSlot,
    required this.scheme,
  });

  final String seriesId;
  final SeriesDetailComicItem item;
  final int index;
  final SeriesMemberCoverSlot? coverSlot;
  final M3EColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final String? comicId = item.comic?.comicId;
    if (comicId != null && coverSlot != null) {
      return KeyedSubtree(
        key: ValueKey<String>('cover-$comicId'),
        child: coverSlot!(
          SeriesMemberCoverSlotArgs(
            comicId: comicId,
            gridIndex: index,
            coverViewportScope: 'series-detail:$seriesId',
          ),
        ),
      );
    }
    return item.cover ??
        ColoredBox(
          color: scheme.surfaceContainerHigh,
          child: Icon(Icons.image_outlined, color: scheme.onSurfaceVariant),
        );
  }
}
