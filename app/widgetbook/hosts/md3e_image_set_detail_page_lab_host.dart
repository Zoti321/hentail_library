import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_page.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:riverpod/misc.dart' show Override;

import '../preview/md3e_image_set_browse_preview_data.dart';

/// Lab / Widgetbook：Image set detail with optional read-only facets (no FRB).
class ImageSetDetailPageLabHost extends StatelessWidget {
  const ImageSetDetailPageLabHost({
    super.key,
    this.imageSet = Md3eImageSetBrowsePreviewData.alpha,
    this.facets = Md3eImageSetBrowsePreviewData.alphaFacets,
    this.images = Md3eImageSetBrowsePreviewData.alphaImages,
    this.artworks,
    this.hiddenArtworks = 0,
  });

  final ImageSet imageSet;
  final ImageSetFacets facets;
  final List<ImageSetImage> images;

  /// Null derives one single-page Artwork per image.
  final List<ImageSetArtwork>? artworks;
  final int hiddenArtworks;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: _overrides(
        imageSet: imageSet,
        facets: facets,
        images: images,
        artworks:
            artworks ??
            <ImageSetArtwork>[
              for (final ImageSetImage i in images)
                ImageSetArtwork(
                  artworkId: i.imageSetImageId,
                  title: i.name,
                  pageImageIds: <String>[i.imageSetImageId],
                ),
            ],
        hiddenArtworks: hiddenArtworks,
      ),
      child: ImageSetDetailPage(
        libraryId: imageSet.libraryId,
        imageSet: imageSet,
      ),
    );
  }
}

List<Override> _overrides({
  required ImageSet imageSet,
  required ImageSetFacets facets,
  required List<ImageSetImage> images,
  required List<ImageSetArtwork> artworks,
  required int hiddenArtworks,
}) => <Override>[
  libraryRevisionStateProvider.overrideWithValue(const LibraryRevisionState()),
  imageSetArtworksProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => artworks,
  ),
  imageSetHiddenArtworkCountProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => hiddenArtworks,
  ),
  imageSetImagesQueryProvider.overrideWithValue(
    (String libraryId, String imageSetId) async =>
        imageSetId == imageSet.imageSetId ? images : const <ImageSetImage>[],
  ),
  imageSetFacetsQueryProvider.overrideWithValue(
    (String imageSetId) async =>
        imageSetId == imageSet.imageSetId ? facets : ImageSetFacets.empty,
  ),
  imageSetPageBytesQueryProvider.overrideWithValue(
    (String libraryId, ImageSetImage image) async =>
        Md3eImageSetBrowsePreviewData.png1x1,
  ),
  imageSetEnsureCoverQueryProvider.overrideWithValue(
    ({
      required String libraryId,
      required String imageSetId,
      required ThumbnailPriority priority,
    }) async => Md3eImageSetBrowsePreviewData.png1x1,
  ),
  imageSetFindCoverQueryProvider.overrideWithValue(
    (String imageSetId) async => Md3eImageSetBrowsePreviewData.png1x1,
  ),
  imageSetReaderEntryCommandProvider.overrideWithValue((_) {}),
];
