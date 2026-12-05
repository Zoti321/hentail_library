import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/features/image_set_library/presentation/patterns/metadata_edit/image_set_artwork_metadata_edit_present.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_metadata.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_page_header.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_page_sliver.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_page_manage_sheet.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Artwork 详情浏览页：封面 / 阅读 CTA / 只读元数据 / 页网格；编辑与页管理走页头入口。
/// 无 Author 编辑入口（ADR-0079 §6）。
class ImageSetArtworkDetailPage extends ConsumerStatefulWidget {
  const ImageSetArtworkDetailPage({
    super.key,
    required this.libraryId,
    required this.imageSet,
    required this.artworkId,
  });

  final String libraryId;
  final ImageSet imageSet;
  final String artworkId;

  @override
  ConsumerState<ImageSetArtworkDetailPage> createState() =>
      _ImageSetArtworkDetailPageState();
}

class _ImageSetArtworkDetailPageState
    extends ConsumerState<ImageSetArtworkDetailPage> {
  ImageSetArtworkKey get _artworkKey =>
      (libraryId: widget.libraryId, artworkId: widget.artworkId);

  void _readArtwork(ImageSetArtwork artwork) =>
      ref.read(imageSetReaderEntryCommandProvider)(
        ImageSetReaderEntry(
          libraryId: widget.libraryId,
          imageSetId: widget.imageSet.imageSetId,
          imageSetImageId: artwork.pageImageIds.first,
          index: 0,
          artworkId: artwork.artworkId,
        ),
      );

  Future<void> _openMetadataEdit(
    ImageSetArtwork artwork,
    ImageSetArtworkFacets facets,
  ) => showImageSetArtworkMetadataEdit(
    context: context,
    libraryId: widget.libraryId,
    artwork: artwork,
    initialFacets: facets,
  );

  Future<void> _openPageManage(
    ImageSetArtwork artwork,
    Map<String, ImageSetImage> imageById,
  ) async {
    final ArtworkPageManageResult? result = await showImageSetArtworkPageManage(
      context: context,
      libraryId: widget.libraryId,
      imageSetId: widget.imageSet.imageSetId,
      artwork: artwork,
      imageById: imageById,
    );
    if (result?.sourceEmptied == true && mounted) {
      await Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final double horizontalInset = layout.horizontalInset;
    final AsyncValue<List<ImageSetArtwork>> artworks = ref.watch(
      imageSetArtworksProvider((
        libraryId: widget.libraryId,
        imageSetId: widget.imageSet.imageSetId,
      )),
    );
    final ImageSetArtwork? artwork = artworks.asData?.value
        .where((ImageSetArtwork a) => a.artworkId == widget.artworkId)
        .firstOrNull;
    final List<ImageSetImage> images =
        ref
            .watch(
              imageSetImagesProvider((
                libraryId: widget.libraryId,
                imageSetId: widget.imageSet.imageSetId,
              )),
            )
            .asData
            ?.value ??
        const <ImageSetImage>[];
    final ImageSetArtworkFacets facets =
        ref.watch(imageSetArtworkFacetsProvider(_artworkKey)).asData?.value ??
        ImageSetArtworkFacets.empty;
    final Map<String, ImageSetImage> imageById = <String, ImageSetImage>{
      for (final ImageSetImage i in images) i.imageSetImageId: i,
    };

    final Widget header = PinnedToolbarChrome(
      child: Row(
        children: <Widget>[
          DetailHeaderBackButton(
            onBack: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(),
          if (artwork != null) ...<Widget>[
            DetailHeaderEditButton(
              key: const Key('artworkDetailEdit'),
              onEdit: () => _openMetadataEdit(artwork, facets),
              tooltip: l10n.artworkDetailEditMetadata,
            ),
            DetailHeaderIconButton(
              key: const Key('artworkDetailManagePages'),
              icon: Symbols.checklist,
              tooltip: l10n.artworkDetailManagePages,
              semanticLabel: l10n.artworkDetailManagePages,
              onPressed: () => _openPageManage(artwork, imageById),
              iconColor: scheme.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );

    return ColoredBox(
      color: labBrowseCanvasColor(scheme),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverPersistentHeader(
                pinned: true,
                delegate: PageHeaderDelegate(layout: layout, child: header),
              ),
              if (artwork == null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _ImageSetArtworkDetailPlaceholder(
                    l10n: l10n,
                    artworks: artworks,
                  ),
                )
              else
                _ImageSetArtworkDetailBody(
                  libraryId: widget.libraryId,
                  imageSet: widget.imageSet,
                  artwork: artwork,
                  imageById: imageById,
                  facets: facets,
                  horizontalInset: horizontalInset,
                  onRead: () => _readArtwork(artwork),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImageSetArtworkDetailPlaceholder extends StatelessWidget {
  const _ImageSetArtworkDetailPlaceholder({
    required this.l10n,
    required this.artworks,
  });

  final AppLocalizations l10n;
  final AsyncValue<List<ImageSetArtwork>> artworks;

  @override
  Widget build(BuildContext context) {
    if (artworks.hasError) {
      return Center(child: Text(appErrorMessage(artworks.error!)));
    }
    if (artworks.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(child: Text(l10n.artworkDetailNotFound));
  }
}

class _ImageSetArtworkDetailBody extends StatelessWidget {
  const _ImageSetArtworkDetailBody({
    required this.libraryId,
    required this.imageSet,
    required this.artwork,
    required this.imageById,
    required this.facets,
    required this.horizontalInset,
    required this.onRead,
  });

  final String libraryId;
  final ImageSet imageSet;
  final ImageSetArtwork artwork;
  final Map<String, ImageSetImage> imageById;
  final ImageSetArtworkFacets facets;
  final double horizontalInset;
  final VoidCallback onRead;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final EdgeInsets padding = EdgeInsets.fromLTRB(
      horizontalInset,
      0,
      horizontalInset,
      theme.spacing.lg,
    );
    final Widget viewing = _ImageSetArtworkViewingArea(
      libraryId: libraryId,
      imageSet: imageSet,
      artwork: artwork,
      cover: imageById[artwork.coverImageId],
      onRead: onRead,
    );
    final Widget metadata = ImageSetArtworkDetailMetadataReadonly(
      artwork: artwork,
      facets: facets,
    );
    final ImageSetArtworkDetailPageHeader pageHeader =
        ImageSetArtworkDetailPageHeader(
          l10n: l10n,
          theme: theme,
          artwork: artwork,
        );
    final ImageSetArtworkDetailPageSliver pageSliver =
        ImageSetArtworkDetailPageSliver(
          libraryId: libraryId,
          artwork: artwork,
          imageById: imageById,
          theme: theme,
        );

    return SliverLayoutBuilder(
      builder: (BuildContext context, constraints) {
        if (constraints.crossAxisExtent >= Breakpoints.expanded) {
          return SliverPadding(
            padding: padding,
            sliver: SliverToBoxAdapter(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    flex: 5,
                    child: Column(
                      key: const Key('artworkDetailLeftColumn'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        viewing,
                        SizedBox(height: theme.spacing.lg),
                        metadata,
                      ],
                    ),
                  ),
                  SizedBox(width: theme.spacing.lg),
                  Expanded(
                    flex: 4,
                    child: Column(
                      key: const Key('artworkDetailRightColumn'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        pageHeader,
                        CustomScrollView(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          slivers: <Widget>[pageSliver],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return SliverMainAxisGroup(
          slivers: <Widget>[
            SliverPadding(
              padding: padding,
              sliver: SliverToBoxAdapter(
                child: Column(
                  key: const Key('artworkDetailSingleColumn'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    viewing,
                    SizedBox(height: theme.spacing.lg),
                    metadata,
                    SizedBox(height: theme.spacing.lg),
                    pageHeader,
                  ],
                ),
              ),
            ),
            ImageSetArtworkDetailPageSliver(
              libraryId: libraryId,
              artwork: artwork,
              imageById: imageById,
              theme: theme,
              padding: padding,
            ),
          ],
        );
      },
    );
  }
}

class _ImageSetArtworkViewingArea extends ConsumerWidget {
  const _ImageSetArtworkViewingArea({
    required this.libraryId,
    required this.imageSet,
    required this.artwork,
    required this.cover,
    required this.onRead,
  });

  final String libraryId;
  final ImageSet imageSet;
  final ImageSetArtwork artwork;
  final ImageSetImage? cover;
  final VoidCallback onRead;

  void _openImageSet(WidgetRef ref) {
    ref
        .read(appNavigatorProvider)
        .pushImageSetDetail(libraryId, imageSet.imageSetId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final M3EThemeData theme = M3ETheme.of(context);
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: AspectRatio(
            aspectRatio: 2 / 3,
            child: ImageSetLetterboxedPageImage(
              libraryId: libraryId,
              image: cover,
              variant: ComicCoverPlaceholderVariant.detail,
            ),
          ),
        ),
        SizedBox(height: theme.spacing.md),
        Text(
          artwork.title,
          key: const Key('artworkDetailTitle'),
          style: theme.typeScale.headlineSmall.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.md),
        M3EButton(
          key: const Key('artworkDetailRead'),
          onPressed: onRead,
          style: M3EButtonStyle.filled,
          label: Text(l10n.artworkReadThis),
        ),
        SizedBox(height: theme.spacing.sm),
        InkWell(
          key: const Key('artworkDetailImageSetEntry'),
          borderRadius: BorderRadius.circular(context.tokens.radius.md),
          onTap: () => _openImageSet(ref),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: theme.spacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.artworkDetailImageSet,
                  style: theme.typeScale.labelMedium.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  imageSet.name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typeScale.bodyLarge.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
