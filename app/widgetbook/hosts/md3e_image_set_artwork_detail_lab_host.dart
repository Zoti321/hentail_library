import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/reorganize_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_facet_dictionary_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_page.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:riverpod/misc.dart' show Override;

import '../preview/md3e_image_set_browse_preview_data.dart';

/// Lab / Widgetbook：Artwork 详情页（无 FRB；编辑写入为空操作）。
class ImageSetArtworkDetailPageLabHost extends StatelessWidget {
  const ImageSetArtworkDetailPageLabHost({
    super.key,
    this.artwork = _defaultArtwork,
    this.images = Md3eImageSetBrowsePreviewData.alphaImages,
    this.facets = ImageSetArtworkFacets.empty,
  });

  static const ImageSetArtwork _defaultArtwork = ImageSetArtwork(
    artworkId: 'lab-artwork',
    title: 'Lab artwork',
    pageImageIds: <String>['a1', 'a2'],
    links: <String>['https://example.com/a', 'https://example.com/b'],
  );

  final ImageSetArtwork artwork;
  final List<ImageSetImage> images;
  final ImageSetArtworkFacets facets;

  @override
  Widget build(BuildContext context) {
    final ImageSet imageSet = Md3eImageSetBrowsePreviewData.alpha;
    return ProviderScope(
      overrides: _overrides(
        imageSet: imageSet,
        artwork: artwork,
        images: images,
        facets: facets,
      ),
      child: ImageSetArtworkDetailPage(
        libraryId: imageSet.libraryId,
        imageSet: imageSet,
        artworkId: artwork.artworkId,
      ),
    );
  }
}

List<Override> _overrides({
  required ImageSet imageSet,
  required ImageSetArtwork artwork,
  required List<ImageSetImage> images,
  required ImageSetArtworkFacets facets,
}) => <Override>[
  libraryRevisionStateProvider.overrideWithValue(const LibraryRevisionState()),
  imageSetArtworksProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => <ImageSetArtwork>[artwork],
  ),
  imageSetImagesQueryProvider.overrideWithValue(
    (String libraryId, String imageSetId) async => images,
  ),
  imageSetArtworkFacetsProvider.overrideWith(
    (Ref ref, ImageSetArtworkKey key) async => facets,
  ),
  imageSetFacetDictionaryProvider.overrideWith(
    (Ref ref, ImageSetNamedFacetKind kind) async => const <String>[],
  ),
  imageSetEditArtworkProvider.overrideWith(
    (Ref ref) => EditImageSetArtworkUseCase(
      const _LabArtworkPort(),
      const _LabEventPublisher(),
    ),
  ),
  imageSetReorganizeArtworkProvider.overrideWith(
    (Ref ref) => ReorganizeImageSetArtworkUseCase(
      const _LabArtworkPort(),
      const _LabEventPublisher(),
    ),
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
  imageSetEnsureImageThumbQueryProvider.overrideWithValue(
    ({
      required String libraryId,
      required String imageSetImageId,
      required ThumbnailPriority priority,
    }) async => Md3eImageSetBrowsePreviewData.png1x1,
  ),
  imageSetFindImageThumbQueryProvider.overrideWithValue(
    (String imageSetImageId) async => Md3eImageSetBrowsePreviewData.png1x1,
  ),
  imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
    () => const Stream<ImageSetImageThumbEvent>.empty(),
  ),
  imageSetReaderEntryCommandProvider.overrideWithValue((_) {}),
];

class _LabArtworkPort implements ImageSetArtworkPort {
  const _LabArtworkPort();

  @override
  Future<List<ImageSetArtwork>> listArtworks({
    required String libraryId,
    required String imageSetId,
  }) async => const <ImageSetArtwork>[];

  @override
  Future<int> countTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) async => 0;

  @override
  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<List<TrashedArtworkEntry>> listTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) async => const <TrashedArtworkEntry>[];

  @override
  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<String> splitArtwork({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async => artworkId;

  @override
  Future<void> moveArtworkPages({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async {}

  @override
  Future<ImageSetArtworkFacets> getArtworkFacets({
    required String libraryId,
    required String artworkId,
  }) async => ImageSetArtworkFacets.empty;

  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async {}

  @override
  Future<void> updateArtworkLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  }) async {}

  @override
  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) async {}
}

class _LabEventPublisher implements DomainEventPublisher {
  const _LabEventPublisher();

  @override
  void publish(DomainEvent event) {}
}
