import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/application/manage_trashed_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_page.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/domain/events/domain_event.dart';
import 'package:hentai_library/shared/domain/events/domain_event_publisher.dart';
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
    this.loading = false,
  });

  final ImageSet imageSet;
  final ImageSetFacets facets;
  final List<ImageSetImage> images;

  /// Null derives one single-page Artwork per image.
  final List<ImageSetArtwork>? artworks;
  final int hiddenArtworks;

  /// 图片列表 future 不完成，用于加载态。
  final bool loading;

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
        loading: loading,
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
  required bool loading,
}) => <Override>[
  libraryRevisionStateProvider.overrideWithValue(const LibraryRevisionState()),
  imageSetArtworksProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => artworks,
  ),
  imageSetHiddenArtworkCountProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => hiddenArtworks,
  ),
  imageSetImagesQueryProvider.overrideWithValue(
    loading
        ? (String libraryId, String imageSetId) =>
              Completer<List<ImageSetImage>>().future
        : (String libraryId, String imageSetId) async =>
              imageSetId == imageSet.imageSetId
              ? images
              : const <ImageSetImage>[],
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
  imageSetTrashedArtworkEntriesProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async =>
        const <TrashedArtworkEntry>[],
  ),
  imageSetManageTrashedArtworksProvider.overrideWith(
    (Ref ref) => ManageTrashedImageSetArtworksUseCase(
      const _LabNoopArtworkPort(),
      _LabNoopEvents(),
    ),
  ),
];

/// Lab 写入为空操作；仅读取与回收站区域渲染所需，其余方法不会被调用。
class _LabNoopArtworkPort implements ImageSetArtworkPort {
  const _LabNoopArtworkPort();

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
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _LabNoopEvents implements DomainEventPublisher {
  const _LabNoopEvents();

  @override
  void publish(DomainEvent event) {}
}
