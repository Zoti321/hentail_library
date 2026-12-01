import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// Artwork catalog cell: [ComicCard] with letterboxed page-cover bytes.
class ImageSetArtworkTile extends StatelessWidget {
  const ImageSetArtworkTile({
    super.key,
    required this.libraryId,
    required this.artwork,
    required this.cover,
    required this.onTap,
    required this.onLongPress,
    required this.onSecondaryTap,
    this.selected,
  });

  final String libraryId;
  final ImageSetArtwork artwork;

  /// Catalog row for [ImageSetArtwork.coverImageId]; null while images are unresolved.
  final ImageSetImage? cover;

  /// 点击：打开作品详情（或多选切换）。
  final VoidCallback onTap;

  /// 移动端长按：底部动作面板。
  final VoidCallback onLongPress;

  /// 桌面右键：上下文菜单（全局坐标）。
  final ValueChanged<Offset> onSecondaryTap;

  /// 多选模式：null 为非多选；非 null 时显示复选框（true 为已选）。
  final bool? selected;

  @override
  Widget build(BuildContext context) {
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
        cover: ImageSetLetterboxedPageImage(
          libraryId: libraryId,
          image: cover,
        ),
        selectionMode: selectionMode,
        selected: selected ?? false,
        onSelectionChanged: selectionMode ? (_) => onTap() : null,
        onTap: onTap,
      ),
    );
  }
}
