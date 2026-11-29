import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_actions.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_empty_state.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_tile.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_copy_images_action.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_mutation_section.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_header.dart';
import 'package:hentai_library/features/image_set_library/presentation/patterns/metadata_edit/image_set_metadata_edit_present.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_row_grid_sliver.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Image set 详情：顶栏 + Artwork 网格（A1：主网格以 Artwork 为单位，原图选择/翻页/右键移出主网格）。
class ImageSetDetailPage extends ConsumerStatefulWidget {
  const ImageSetDetailPage({
    super.key,
    required this.libraryId,
    required this.imageSet,
  });

  final String libraryId;
  final ImageSet imageSet;

  @override
  ConsumerState<ImageSetDetailPage> createState() => _ImageSetDetailPageState();
}

class _ImageSetDetailPageState extends ConsumerState<ImageSetDetailPage> {
  bool _copying = false;
  late ImageSet _imageSet;

  @override
  void initState() {
    super.initState();
    _imageSet = widget.imageSet;
  }

  bool get _canCopyIn {
    final ImageSetLibraryGates? gates = ref
        .watch(imageSetLibraryGatesProvider(widget.libraryId))
        .asData
        ?.value;
    return gates?.resourceMutation == true;
  }

  Future<void> _copyImagesIn() async {
    if (_copying || !_canCopyIn) {
      return;
    }
    final List<String> paths = await pickImageSetCopySourcePaths(context);
    if (paths.isEmpty || !mounted) {
      return;
    }
    setState(() => _copying = true);
    try {
      await ref.read(imageSetCopyImagesInCommandProvider)(
        widget.libraryId,
        _imageSet.imageSetId,
        paths,
      );
    } finally {
      if (mounted) {
        setState(() => _copying = false);
      }
    }
  }

  ImageSetImagesKey get _imagesKey =>
      (libraryId: widget.libraryId, imageSetId: _imageSet.imageSetId);

  ImageSetArtworkScope get _artworkScope =>
      (libraryId: widget.libraryId, imageSetId: _imageSet.imageSetId);

  void _readEntry(ImageSetReaderEntry entry) =>
      ref.read(imageSetReaderEntryCommandProvider)(entry);

  /// 阅读全部：整套，标题为 Image set 名。
  void _readAll(List<ImageSetImage> images) => _readEntry(
    ImageSetReaderEntry(
      libraryId: widget.libraryId,
      imageSetId: _imageSet.imageSetId,
      imageSetImageId: images.first.imageSetImageId,
      index: 0,
    ),
  );

  /// 阅读此作品：仅该 Artwork 的未回收页，标题为作品名。
  void _readArtwork(ImageSetArtwork artwork) => _readEntry(
    ImageSetReaderEntry(
      libraryId: widget.libraryId,
      imageSetId: _imageSet.imageSetId,
      imageSetImageId: artwork.pageImageIds.first,
      index: 0,
      artworkId: artwork.artworkId,
    ),
  );

  void _editArtwork(ImageSetArtwork artwork) =>
      ref.read(appNavigatorProvider).pushImageSetArtworkDetail(
        libraryId: widget.libraryId,
        imageSetId: _imageSet.imageSetId,
        artworkId: artwork.artworkId,
      );

  Future<void> _trashArtwork(ImageSetArtwork artwork) async {
    final AppLocalizations l10n = context.l10n;
    final bool confirmed = await showConfirmDialog(
      context,
      title: l10n.artworkTrash,
      content: Text(l10n.artworkTrashConfirmContent(artwork.title)),
      confirmLabel: l10n.commonDelete,
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await ref.read(imageSetTrashArtworksCommandProvider)(
        libraryId: widget.libraryId,
        artworkIds: <String>[artwork.artworkId],
      );
      if (mounted) {
        showSuccessSnackbar(context, l10n.artworkTrashedToast);
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    }
  }

  Future<void> _openMetadataEdit() async {
    final ImageSetFacets facets = await ref.read(imageSetFacetsQueryProvider)(
      _imageSet.imageSetId,
    );
    if (!mounted) {
      return;
    }
    final ImageSet? updated = await showImageSetMetadataEditSheet(
      context: context,
      imageSet: _imageSet,
      initialFacets: facets,
    );
    if (updated != null && mounted) {
      setState(() => _imageSet = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final double horizontalInset = PageLayoutSpec.of(context).horizontalInset;
    final AsyncValue<List<ImageSetImage>> images = ref.watch(
      imageSetImagesProvider(_imagesKey),
    );

    final List<ImageSetImage> list =
        images.asData?.value ?? const <ImageSetImage>[];

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalInset,
                vertical: theme.spacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  DetailHeaderBackButton(
                    onBack: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  if (list.isNotEmpty) ...<Widget>[
                    M3EButton(
                      key: const Key('imageSetDetailReadAll'),
                      onPressed: () => _readAll(list),
                      style: M3EButtonStyle.filled,
                      label: Text(l10n.imageSetReadAll),
                    ),
                    SizedBox(width: theme.spacing.sm),
                  ],
                  DetailHeaderIconButton(
                    icon: Symbols.edit,
                    tooltip: l10n.imageSetMetadataEditEnter,
                    semanticLabel: l10n.imageSetMetadataEditEnter,
                    onPressed: _openMetadataEdit,
                    iconColor: theme.colorScheme.onSurfaceVariant,
                  ),
                  if (_canCopyIn) ...<Widget>[
                    SizedBox(width: theme.spacing.sm),
                    M3EButton(
                      key: const Key('imageSetDetailAdd'),
                      onPressed: _copying ? null : _copyImagesIn,
                      style: M3EButtonStyle.tonal,
                      label: _copying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.imageSetMutationCopyImages),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: images.when(
                data: (List<ImageSetImage> list) => _buildBrowseScroll(
                  l10n: l10n,
                  theme: theme,
                  horizontalInset: horizontalInset,
                  title: _imageSet.name,
                  images: list,
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object error, StackTrace _) =>
                    Center(child: Text(appErrorMessage(error))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrowseScroll({
    required AppLocalizations l10n,
    required M3EThemeData theme,
    required double horizontalInset,
    required String title,
    required List<ImageSetImage> images,
  }) {
    final AsyncValue<List<ImageSetArtwork>> artworks = ref.watch(
      imageSetArtworksProvider(_artworkScope),
    );
    final Map<String, ImageSetImage> imageById = <String, ImageSetImage>{
      for (final ImageSetImage i in images) i.imageSetImageId: i,
    };
    final List<ImageSetArtwork> list =
        artworks.asData?.value ?? const <ImageSetArtwork>[];

    return CustomScrollView(
      key: const ValueKey<String>('imageSetDetailScroll'),
      slivers: <Widget>[
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            horizontalInset,
            0,
            horizontalInset,
            theme.spacing.md,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ImageSetDetailHeader(
                  libraryId: widget.libraryId,
                  imageSetId: _imageSet.imageSetId,
                  title: title,
                  imageCount: images.length,
                ),
                SizedBox(height: theme.spacing.sm),
                ImageSetDetailMutationSection(
                  libraryId: widget.libraryId,
                  imageSet: _imageSet,
                ),
              ],
            ),
          ),
        ),
        if (artworks.hasError)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text(appErrorMessage(artworks.error!))),
          )
        else if (artworks.isLoading && list.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (list.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: _emptyState(images.isEmpty)),
          )
        else
          ImageSetRowGridSliver(
            key: const Key('imageSetDetailGallery'),
            itemCount: list.length,
            itemBuilder: (BuildContext context, int index) {
              final ImageSetArtwork artwork = list[index];
              return ImageSetArtworkTile(
                key: ValueKey<String>(artwork.artworkId),
                libraryId: widget.libraryId,
                artwork: artwork,
                cover: imageById[artwork.coverImageId],
                onRead: () => _readArtwork(artwork),
                onLongPress: () => showImageSetArtworkActionSheet(
                  context: context,
                  title: artwork.title,
                  actions: imageSetArtworkActions(
                    l10n: l10n,
                    onRead: () => _readArtwork(artwork),
                    onEdit: () => _editArtwork(artwork),
                    onTrash: () => _trashArtwork(artwork),
                  ),
                ),
                onSecondaryTap: (Offset globalPosition) =>
                    showImageSetArtworkPointerMenu(
                      context: context,
                      globalPosition: globalPosition,
                      actions: imageSetArtworkActions(
                        l10n: l10n,
                        onRead: () => _readArtwork(artwork),
                        onEdit: () => _editArtwork(artwork),
                        onTrash: () => _trashArtwork(artwork),
                      ),
                    ),
              );
            },
          ),
        SliverToBoxAdapter(child: SizedBox(height: theme.spacing.lg)),
      ],
    );
  }

  /// Empty grid: no images at all → copy-in next step; images but no visible artwork →
  /// all-trashed (hidden artworks exist) or nothing organized yet.
  Widget _emptyState(bool noImages) {
    if (noImages) {
      return ImageSetArtworkEmptyState(
        kind: ImageSetArtworkEmptyKind.noImages,
        onAddImages: _canCopyIn ? _copyImagesIn : null,
      );
    }
    final int hidden =
        ref
            .watch(imageSetHiddenArtworkCountProvider(_artworkScope))
            .asData
            ?.value ??
        0;
    return ImageSetArtworkEmptyState(
      kind: hidden > 0
          ? ImageSetArtworkEmptyKind.allTrashed
          : ImageSetArtworkEmptyKind.noArtworks,
    );
  }
}
