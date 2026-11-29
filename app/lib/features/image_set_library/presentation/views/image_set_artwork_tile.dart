import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_image_tile.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/image/catalog_image_filter_quality.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Image set detail grid cell for one Artwork: cover (first non-trashed page) + page chip.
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

  /// 点击：阅读此作品。
  final VoidCallback onRead;

  /// 移动端长按：底部动作面板。
  final VoidCallback onLongPress;

  /// 桌面右键：上下文菜单（全局坐标）。
  final ValueChanged<Offset> onSecondaryTap;

  /// 多选模式：null 为非多选；非 null 时显示复选标记（true 为已选）。
  final bool? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final ImageSetImage? image = cover;
    final Color skeletonColor = theme.colorScheme.surfaceContainerHighest;

    final Widget body = image == null
        ? AspectRatio(
            aspectRatio: kImageSetGalleryFallbackAspectRatio,
            child: ColoredBox(color: skeletonColor),
          )
        : ref
              .watch(
                imageSetGalleryPageLayoutProvider((
                  libraryId: libraryId,
                  image: image,
                )),
              )
              .when(
                data: (ImageSetGalleryPageLayout page) => AspectRatio(
                  aspectRatio: page.aspectRatio,
                  child: Image.memory(
                    page.bytes,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                    gaplessPlayback: true,
                    filterQuality: kCatalogImageFilterQuality,
                  ),
                ),
                loading: () => AspectRatio(
                  aspectRatio: imageSetGalleryCatalogAspectRatioOf(image),
                  child: ColoredBox(color: skeletonColor),
                ),
                error: (_, _) => AspectRatio(
                  aspectRatio: kImageSetGalleryFallbackAspectRatio,
                  child: ColoredBox(
                    color: skeletonColor,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              );

    final Widget card = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Stack(
          children: <Widget>[
            body,
            if (selected != null)
              Positioned(
                top: theme.spacing.xs,
                left: theme.spacing.xs,
                child: Icon(
                  selected!
                      ? Symbols.check_circle
                      : Symbols.radio_button_unchecked,
                  key: const Key('imageSetArtworkSelectMark'),
                  color: selected!
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (artwork.showPageChip)
              Positioned(
                top: theme.spacing.xs,
                right: theme.spacing.xs,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(theme.spacing.sm),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: theme.spacing.sm,
                      vertical: theme.spacing.xs,
                    ),
                    child: Text(
                      l10n.artworkPageCount(artwork.pageImageIds.length),
                      key: const Key('imageSetArtworkPageChip'),
                      style: theme.typeScale.labelSmall.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        SizedBox(height: theme.spacing.xs),
        Text(
          artwork.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.typeScale.bodyMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onRead,
      onLongPress: onLongPress,
      onSecondaryTapUp: (TapUpDetails d) => onSecondaryTap(d.globalPosition),
      child: card,
    );
  }
}
