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

  Future<void> _run(Future<void> Function() action, String toast) async {
    try {
      await action();
      if (mounted) {
        showSuccessSnackbar(context, toast);
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  Future<bool> _confirmPurge(int count) => showConfirmDialog(
    context,
    title: context.l10n.imageSetTrashPurgeConfirmTitle,
    content: Text(context.l10n.imageSetTrashPurgeConfirmContent(count)),
    confirmLabel: context.l10n.imageSetTrashPurge,
    destructive: true,
  );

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
              _entryRow(l10n, theme, entry, imageById),
          ],
      ],
    );
  }

  Widget _entryRow(
    AppLocalizations l10n,
    M3EThemeData theme,
    TrashedArtworkEntry entry,
    Map<String, ImageSetImage> imageById,
  ) {
    final int pages = entry.trashedPageImageIds.length;
    final String pagesLabel = l10n.imageSetTrashPagesCount(pages);
    return Column(
      key: ValueKey<String>('imageSetTrashEntry-${entry.artworkId}'),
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
              _action(
                key: Key('imageSetTrashRestore-${entry.artworkId}'),
                tooltip: l10n.imageSetTrashRestore,
                icon: Symbols.restore_from_trash,
                onPressed: () => _run(
                  () => ref
                      .read(imageSetManageTrashedArtworksProvider)
                      .restoreArtworks(
                        libraryId: widget.libraryId,
                        artworkIds: <String>[entry.artworkId],
                      ),
                  l10n.imageSetTrashRestoredToast,
                ),
              ),
              _action(
                key: Key('imageSetTrashPurgeArtwork-${entry.artworkId}'),
                tooltip: l10n.imageSetTrashPurge,
                icon: Symbols.delete_forever,
                onPressed: widget.canPurge
                    ? () async {
                        if (await _confirmPurge(pages) && mounted) {
                          await _run(
                            () => ref
                                .read(imageSetManageTrashedArtworksProvider)
                                .purgeArtworks(
                                  libraryId: widget.libraryId,
                                  artworkIds: <String>[entry.artworkId],
                                ),
                            l10n.imageSetTrashPurgedToast,
                          );
                        }
                      }
                    : null,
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
                  _action(
                    key: Key('imageSetTrashRestorePage-$pageId'),
                    tooltip: l10n.imageSetTrashRestore,
                    icon: Symbols.restore_from_trash,
                    onPressed: () => _run(
                      () => ref
                          .read(imageSetManageTrashedArtworksProvider)
                          .restorePages(
                            libraryId: widget.libraryId,
                            artworkId: entry.artworkId,
                            pageImageIds: <String>[pageId],
                          ),
                      l10n.imageSetTrashRestoredToast,
                    ),
                  ),
                  _action(
                    key: Key('imageSetTrashPurgePage-$pageId'),
                    tooltip: l10n.imageSetTrashPurge,
                    icon: Symbols.delete_forever,
                    onPressed: widget.canPurge
                        ? () async {
                            if (await _confirmPurge(1) && mounted) {
                              await _run(
                                () => ref
                                    .read(imageSetManageTrashedArtworksProvider)
                                    .purgePages(
                                      libraryId: widget.libraryId,
                                      artworkId: entry.artworkId,
                                      pageImageIds: <String>[pageId],
                                    ),
                                l10n.imageSetTrashPurgedToast,
                              );
                            }
                          }
                        : null,
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _action({
    required Key key,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) => M3EIconButton(
    key: key,
    icon: Icon(icon),
    variant: M3EIconButtonVariant.standard,
    size: M3EIconButtonSize.md,
    tooltip: tooltip,
    onPressed: onPressed,
  );
}
