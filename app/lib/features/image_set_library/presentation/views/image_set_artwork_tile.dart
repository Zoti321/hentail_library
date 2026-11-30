import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/models/comic_cover_source.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/card_letterboxed_cover_image.dart';

/// Artwork catalog cell: [ComicCard] with letterboxed page-cover bytes.
class ImageSetArtworkTile extends ConsumerWidget {
  const ImageSetArtworkTile({
    super.key,
    required this.libraryId,
    required this.artwork,
    required this.cover,
    required this.onRead,
    required this.onLongPress,
    required this.onSecondaryTap,
    this.selected,
  });

  final String libraryId;
  final ImageSetArtwork artwork;

  /// Catalog row for [ImageSetArtwork.coverImageId]; null while images are unresolved.
  final ImageSetImage? cover;

  /// 点击：阅读此作品（或多选切换）。
  final VoidCallback onRead;

  /// 移动端长按：底部动作面板。
  final VoidCallback onLongPress;

  /// 桌面右键：上下文菜单（全局坐标）。
  final ValueChanged<Offset> onSecondaryTap;

  /// 多选模式：null 为非多选；非 null 时显示复选框（true 为已选）。
  final bool? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final String pageCountLabel = l10n.artworkPageCount(
      artwork.pageImageIds.length,
    );
    final bool selectionMode = selected != null;

    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onLongPress: onLongPress,
      onSecondaryTapUp: (TapUpDetails details) =>
          onSecondaryTap(details.globalPosition),
      child: ComicCard(
        title: artwork.title,
        subtitle: pageCountLabel,
        cover: _ArtworkLetterboxedCover(
          libraryId: libraryId,
          cover: cover,
        ),
        selectionMode: selectionMode,
        selected: selected ?? false,
        onSelectionChanged: selectionMode ? (_) => onRead() : null,
        onTap: onRead,
      ),
    );
  }
}

class _ArtworkLetterboxedCover extends ConsumerWidget {
  const _ArtworkLetterboxedCover({
    required this.libraryId,
    required this.cover,
  });

  final String libraryId;
  final ImageSetImage? cover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ImageSetImage? image = cover;
    if (image == null) {
      return const ComicCoverPlaceholder(
        variant: ComicCoverPlaceholderVariant.card,
        kind: ComicCoverPlaceholderKind.noCover,
      );
    }

    final AsyncValue<Uint8List> bytes = ref.watch(
      imageSetPageBytesProvider((libraryId: libraryId, image: image)),
    );
    return bytes.when(
      data: (Uint8List data) {
        if (data.isEmpty) {
          return const ComicCoverPlaceholder(
            variant: ComicCoverPlaceholderVariant.card,
            kind: ComicCoverPlaceholderKind.noCover,
          );
        }
        return CardLetterboxedCoverImage(
          cover: ComicCoverSource.bytes(data),
        );
      },
      loading: () => const ComicCoverPlaceholder(
        variant: ComicCoverPlaceholderVariant.card,
        kind: ComicCoverPlaceholderKind.loading,
      ),
      error: (Object _, StackTrace _) => const ComicCoverPlaceholder(
        variant: ComicCoverPlaceholderVariant.card,
        kind: ComicCoverPlaceholderKind.error,
      ),
    );
  }
}
