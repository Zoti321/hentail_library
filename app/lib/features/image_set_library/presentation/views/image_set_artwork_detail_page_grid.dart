import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Max cross-axis extent for Artwork page preview cells.
const double kArtworkPageThumbMaxExtent = 120;

/// Artwork 详情只读页面网格（无多选 / 拆分 / 移页）。
///
/// Builds a lazy [SliverGrid] so only viewport cells ensure preview thumbs.
class ImageSetArtworkDetailPageGrid extends StatelessWidget {
  const ImageSetArtworkDetailPageGrid({
    super.key,
    required this.l10n,
    required this.theme,
    required this.libraryId,
    required this.artwork,
    required this.imageById,
  });

  final AppLocalizations l10n;
  final M3EThemeData theme;
  final String libraryId;
  final ImageSetArtwork artwork;
  final Map<String, ImageSetImage> imageById;

  /// Header for [SliverToBoxAdapter].
  Widget buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${l10n.artworkDetailPagesTitle} · '
          '${l10n.artworkPageCount(artwork.pageImageIds.length)}',
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
      ],
    );
  }

  /// Lazy page preview grid as a sliver.
  Widget buildPageSliver({
    Key? key,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) {
    final List<String> pageIds = artwork.pageImageIds;
    return SliverPadding(
      key: key ?? const Key('artworkDetailPageGrid'),
      padding: padding,
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: kArtworkPageThumbMaxExtent,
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

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(child: buildHeader()),
        buildPageSliver(),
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
