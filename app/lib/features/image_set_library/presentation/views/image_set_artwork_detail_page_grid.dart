import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_image_tile.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Artwork 详情页面网格与多选拆分 / 移出动作条。
class ImageSetArtworkDetailPageGrid extends StatelessWidget {
  const ImageSetArtworkDetailPageGrid({
    super.key,
    required this.l10n,
    required this.theme,
    required this.libraryId,
    required this.artwork,
    required this.imageById,
    required this.selecting,
    required this.selectedPageIds,
    required this.onToggleSelecting,
    required this.onTogglePage,
    required this.onSplit,
    required this.onMove,
  });

  final AppLocalizations l10n;
  final M3EThemeData theme;
  final String libraryId;
  final ImageSetArtwork artwork;
  final Map<String, ImageSetImage> imageById;
  final bool selecting;
  final Set<String> selectedPageIds;
  final VoidCallback onToggleSelecting;
  final ValueChanged<String> onTogglePage;
  final void Function(List<String> pageIds) onSplit;
  final void Function(List<String> pageIds) onMove;

  List<String> get _pagesInOrder => <String>[
    for (final String id in artwork.pageImageIds)
      if (selectedPageIds.contains(id)) id,
  ];

  @override
  Widget build(BuildContext context) {
    final List<String> picked = _pagesInOrder;
    final bool canSplit =
        picked.isNotEmpty && picked.length < artwork.pageImageIds.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${l10n.artworkDetailPagesTitle} · '
                '${l10n.artworkPageCount(artwork.pageImageIds.length)}',
                style: theme.typeScale.titleMedium.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            M3EIconButton(
              key: const Key('artworkDetailPageSelect'),
              icon: Icon(selecting ? Symbols.close : Symbols.checklist),
              variant: M3EIconButtonVariant.standard,
              size: M3EIconButtonSize.md,
              tooltip: selecting
                  ? l10n.artworkSelectExit
                  : l10n.artworkSelectEnter,
              onPressed: onToggleSelecting,
            ),
          ],
        ),
        if (selecting) ...<Widget>[
          SizedBox(height: theme.spacing.sm),
          Wrap(
            key: const Key('artworkDetailPageSelectionBar'),
            spacing: theme.spacing.sm,
            runSpacing: theme.spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                l10n.artworkSelectedCount(picked.length),
                key: const Key('artworkDetailPageSelectedCount'),
              ),
              M3EButton(
                key: const Key('artworkDetailSplit'),
                onPressed: canSplit ? () => onSplit(picked) : null,
                style: M3EButtonStyle.tonal,
                label: Text(l10n.artworkSplitToNew),
              ),
              M3EButton(
                key: const Key('artworkDetailMove'),
                onPressed: picked.isNotEmpty ? () => onMove(picked) : null,
                style: M3EButtonStyle.tonal,
                label: Text(l10n.artworkMoveToArtwork),
              ),
            ],
          ),
          if (picked.length >= artwork.pageImageIds.length)
            Padding(
              padding: EdgeInsets.only(top: theme.spacing.xs),
              child: Text(
                l10n.artworkSplitNeedKeepPage,
                key: const Key('artworkDetailSplitHint'),
                style: theme.typeScale.labelMedium.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
        SizedBox(height: theme.spacing.sm),
        Wrap(
          key: const Key('artworkDetailPageGrid'),
          spacing: theme.spacing.sm,
          runSpacing: theme.spacing.sm,
          children: <Widget>[
            for (final String pageId in artwork.pageImageIds)
              SizedBox(
                width: 120,
                child: GestureDetector(
                  key: ValueKey<String>('artworkPageCell-$pageId'),
                  behavior: HitTestBehavior.opaque,
                  onTap: selecting ? () => onTogglePage(pageId) : null,
                  child: Stack(
                    children: <Widget>[
                      AspectRatio(
                        aspectRatio: 2 / 3,
                        child: imageById[pageId] == null
                            ? ColoredBox(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                              )
                            : ImageSetImageTile(
                                libraryId: libraryId,
                                image: imageById[pageId]!,
                                compactWidth: 120,
                              ),
                      ),
                      if (selecting)
                        Positioned(
                          top: theme.spacing.xs,
                          left: theme.spacing.xs,
                          child: Icon(
                            selectedPageIds.contains(pageId)
                                ? Symbols.check_circle
                                : Symbols.radio_button_unchecked,
                            key: const Key('artworkPageSelectMark'),
                            color: selectedPageIds.contains(pageId)
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// 移动目标选择（底部面板）：列出同图集内其他 Artwork。
class ImageSetArtworkMoveTargetList extends StatelessWidget {
  const ImageSetArtworkMoveTargetList({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.targets,
  });

  final String title;
  final String emptyLabel;
  final List<ImageSetArtwork> targets;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: theme.spacing.lg,
                vertical: theme.spacing.sm,
              ),
              child: Text(
                title,
                style: theme.typeScale.titleMedium.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            if (targets.isEmpty)
              Padding(
                padding: EdgeInsets.all(theme.spacing.lg),
                child: Text(emptyLabel),
              ),
            for (final ImageSetArtwork target in targets)
              ListTile(
                key: ValueKey<String>('artworkMoveTarget-${target.artworkId}'),
                title: Text(target.title),
                onTap: () => Navigator.of(context).pop(target),
              ),
          ],
        ),
      ),
    );
  }
}
