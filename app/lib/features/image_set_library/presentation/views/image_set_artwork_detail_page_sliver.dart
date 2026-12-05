import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Lazy page previews for an artwork detail page.
class ImageSetArtworkDetailPageSliver extends StatelessWidget {
  const ImageSetArtworkDetailPageSliver({
    super.key,
    required this.libraryId,
    required this.artwork,
    required this.imageById,
    required this.theme,
    this.padding = EdgeInsets.zero,
  });

  final String libraryId;
  final ImageSetArtwork artwork;
  final Map<String, ImageSetImage> imageById;
  final M3EThemeData theme;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final List<String> pageIds = artwork.pageImageIds;
    return SliverPadding(
      key: const Key('artworkDetailPageGrid'),
      padding: padding,
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 120,
          childAspectRatio: 2 / 3,
          crossAxisSpacing: theme.spacing.sm,
          mainAxisSpacing: theme.spacing.sm,
        ),
        delegate: SliverChildBuilderDelegate((BuildContext context, int index) {
          final String pageId = pageIds[index];
          return KeyedSubtree(
            key: ValueKey<String>('artworkBrowsePageCell-$pageId'),
            child: ImageSetLetterboxedPageImage(
              libraryId: libraryId,
              image: imageById[pageId],
            ),
          );
        }, childCount: pageIds.length),
      ),
    );
  }
}
