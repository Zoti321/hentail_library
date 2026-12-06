import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Image set 详情内的「回收站」区域（ADR-0079 §10）：恢复 / 彻底删除 Artwork 与页面。
/// [canPurge] 为 false（资源变更关闭）时彻底删除禁用并说明原因，不静默删除磁盘文件。
class ImageSetTrashSection extends ConsumerStatefulWidget {
  const ImageSetTrashSection({
    super.key,
    required this.libraryId,
    required this.imageSetId,
    required this.canPurge,
    this.initiallyExpanded = false,
  });

  final String libraryId;
  final String imageSetId;
  final bool canPurge;

  /// 默认折叠；Widgetbook 等预览场景可直接展开。
  final bool initiallyExpanded;

  @override
  ConsumerState<ImageSetTrashSection> createState() =>
      _ImageSetTrashSectionState();
}

class _ImageSetTrashSectionState extends ConsumerState<ImageSetTrashSection> {
  late bool _expanded = widget.initiallyExpanded;

  ImageSetArtworkScope get _scope =>
      (libraryId: widget.libraryId, imageSetId: widget.imageSetId);

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final AsyncValue<List<TrashedArtworkEntry>> entries = ref.watch(
      imageSetTrashedArtworkEntriesProvider(_scope),
    );
    final List<ImageSetImage> images =
        ref
            .watch(
              imageSetImagesProvider((
                libraryId: widget.libraryId,
                imageSetId: widget.imageSetId,
              )),
            )
            .asData
            ?.value ??
        const <ImageSetImage>[];
    final Map<String, ImageSetImage> imageById = <String, ImageSetImage>{
      for (final ImageSetImage i in images) i.imageSetImageId: i,
    };
    final List<TrashedArtworkEntry> list =
        entries.asData?.value ?? const <TrashedArtworkEntry>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InkWell(
          key: const Key('imageSetTrashToggle'),
          borderRadius: BorderRadius.circular(theme.spacing.sm),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: theme.spacing.sm),
            child: Row(
              children: <Widget>[
                Icon(Symbols.delete, color: theme.colorScheme.onSurfaceVariant),
                SizedBox(width: theme.spacing.sm),
                Expanded(
                  child: Text(
                    l10n.imageSetTrashSectionTitle,
                    style: theme.typeScale.titleMedium.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                Icon(
                  _expanded ? Symbols.expand_less : Symbols.expand_more,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          if (entries.isLoading && list.isEmpty)
            const Center(child: CircularProgressIndicator())
          else if (list.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: theme.spacing.sm),
              child: Text(
                l10n.imageSetTrashEmpty,
                style: theme.typeScale.bodyMedium.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else ...<Widget>[
            if (!widget.canPurge)
              Padding(
                padding: EdgeInsets.only(bottom: theme.spacing.sm),
                child: Text(
                  l10n.imageSetTrashPurgeDisabled,
                  key: const Key('imageSetTrashPurgeHint'),
                  style: theme.typeScale.labelMedium.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final TrashedArtworkEntry entry in list)
              _ImageSetTrashEntryRow(
                key: ValueKey<String>('imageSetTrashEntry-${entry.artworkId}'),
                libraryId: widget.libraryId,
                canPurge: widget.canPurge,
                entry: entry,
                imageById: imageById,
              ),
          ],
      ],
    );
  }
}

class _ImageSetTrashEntryRow extends ConsumerWidget {
  const _ImageSetTrashEntryRow({
    super.key,
    required this.libraryId,
    required this.canPurge,
    required this.entry,
    required this.imageById,
  });

  final String libraryId;
  final bool canPurge;
  final TrashedArtworkEntry entry;
  final Map<String, ImageSetImage> imageById;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
    String toast,
  ) async {
    try {
      await action();
      if (context.mounted) {
        showSuccessSnackbar(context, toast);
      }
    } catch (err) {
      if (context.mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  Future<bool> _confirmPurge(BuildContext context, int count) =>
      showConfirmDialog(
        context,
        title: context.l10n.imageSetTrashPurgeConfirmTitle,
        content: Text(context.l10n.imageSetTrashPurgeConfirmContent(count)),
        confirmLabel: context.l10n.imageSetTrashPurge,
        destructive: true,
      );

  Future<void> _restoreArtwork(BuildContext context, WidgetRef ref) => _run(
    context,
    () => ref
        .read(imageSetManageTrashedArtworksProvider)
        .restoreArtworks(
          libraryId: libraryId,
          artworkIds: <String>[entry.artworkId],
        ),
    context.l10n.imageSetTrashRestoredToast,
  );

  Future<void> _purgeArtwork(BuildContext context, WidgetRef ref) async {
    if (!canPurge ||
        !await _confirmPurge(context, entry.trashedPageImageIds.length) ||
        !context.mounted) {
      return;
    }
    await _run(
      context,
      () => ref
          .read(imageSetManageTrashedArtworksProvider)
          .purgeArtworks(
            libraryId: libraryId,
            artworkIds: <String>[entry.artworkId],
          ),
      context.l10n.imageSetTrashPurgedToast,
    );
  }

  Future<void> _restorePage(
    BuildContext context,
    WidgetRef ref,
    String pageId,
  ) => _run(
    context,
    () => ref
        .read(imageSetManageTrashedArtworksProvider)
        .restorePages(
          libraryId: libraryId,
          artworkId: entry.artworkId,
          pageImageIds: <String>[pageId],
        ),
    context.l10n.imageSetTrashRestoredToast,
  );

  Future<void> _purgePage(
    BuildContext context,
    WidgetRef ref,
    String pageId,
  ) async {
    if (!canPurge || !await _confirmPurge(context, 1) || !context.mounted) {
      return;
    }
    await _run(
      context,
      () => ref
          .read(imageSetManageTrashedArtworksProvider)
          .purgePages(
            libraryId: libraryId,
            artworkId: entry.artworkId,
            pageImageIds: <String>[pageId],
          ),
      context.l10n.imageSetTrashPurgedToast,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final int pages = entry.trashedPageImageIds.length;
    final String pagesLabel = l10n.imageSetTrashPagesCount(pages);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typeScale.bodyLarge.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    entry.artworkTrashed
                        ? '${l10n.imageSetTrashArtworkTrashed} · $pagesLabel'
                        : pagesLabel,
                    style: theme.typeScale.labelMedium.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (entry.artworkTrashed) ...<Widget>[
              _TrashActionButton(
                key: Key('imageSetTrashRestore-${entry.artworkId}'),
                tooltip: l10n.imageSetTrashRestore,
                icon: Symbols.restore_from_trash,
                onPressed: () => _restoreArtwork(context, ref),
              ),
              _TrashActionButton(
                key: Key('imageSetTrashPurgeArtwork-${entry.artworkId}'),
                tooltip: l10n.imageSetTrashPurge,
                icon: Symbols.delete_forever,
                onPressed: canPurge ? () => _purgeArtwork(context, ref) : null,
              ),
            ],
          ],
        ),
        if (!entry.artworkTrashed)
          for (final String pageId in entry.trashedPageImageIds)
            Padding(
              padding: EdgeInsets.only(left: theme.spacing.md),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      imageById[pageId]?.name ?? pageId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _TrashActionButton(
                    key: Key('imageSetTrashRestorePage-$pageId'),
                    tooltip: l10n.imageSetTrashRestore,
                    icon: Symbols.restore_from_trash,
                    onPressed: () => _restorePage(context, ref, pageId),
                  ),
                  _TrashActionButton(
                    key: Key('imageSetTrashPurgePage-$pageId'),
                    tooltip: l10n.imageSetTrashPurge,
                    icon: Symbols.delete_forever,
                    onPressed: canPurge
                        ? () => _purgePage(context, ref, pageId)
                        : null,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _TrashActionButton extends StatelessWidget {
  const _TrashActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return M3EIconButton(
      icon: Icon(icon),
      variant: M3EIconButtonVariant.standard,
      size: M3EIconButtonSize.md,
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }
}
