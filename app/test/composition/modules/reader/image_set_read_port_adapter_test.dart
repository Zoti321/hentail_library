import 'dart:typed_data';

import 'package:hentai_library/composition/modules/reader/image_set_read_port_adapter.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets_patch.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_session.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_repository.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:test/test.dart';

class _Repo implements ImageSetRepository {
  _Repo({required this.sets, required this.pages});

  final List<ImageSet> sets;
  final List<ImageSetImage> pages;

  @override
  Future<List<ImageSet>> listImageSets(String libraryId) async => sets;

  @override
  Future<List<ImageSet>> listNonEmptyImageSets(String libraryId) async => sets;

  @override
  Future<PagedImageSetCatalog> fetchCatalogPage({
    required String libraryId,
    required PageRequest request,
    required ImageSetBrowsePreferences preferences,
  }) => throw UnimplementedError();

  @override
  Future<ImageSetFacets> fetchFacets(String imageSetId) =>
      throw UnimplementedError();

  @override
  Future<void> updateName(String imageSetId, String name) =>
      throw UnimplementedError();

  @override
  Future<void> setNameLocked(String imageSetId, {required bool locked}) =>
      throw UnimplementedError();

  @override
  Future<void> updateFacets(String imageSetId, ImageSetFacetsPatch patch) =>
      throw UnimplementedError();

  @override
  Future<List<ImageSetImage>> listImageSetImages(
    String libraryId,
    String imageSetId,
  ) async => pages;

  @override
  Future<ImageSetReaderSession> openReaderSession(
    String libraryId,
    String imageSetId,
    int startIndex,
  ) async => ImageSetReaderSession(
    libraryId: libraryId,
    imageSetId: imageSetId,
    pages: pages,
    startIndex: startIndex,
  );

  @override
  Future<Uint8List> loadPageBytes(String libraryId, ImageSetImage image) =>
      throw UnimplementedError();

  @override
  Future<Uint8List?> findCover(String imageSetId) => throw UnimplementedError();

  @override
  Future<Uint8List?> ensureCover({
    required String libraryId,
    required String imageSetId,
    required ThumbnailPriority priority,
  }) => throw UnimplementedError();

  @override
  Future<ImageSetLibraryGates> getLibraryGates(String libraryId) =>
      throw UnimplementedError();

  @override
  Future<void> setResourceMutation(
    String libraryId, {
    required bool enabled,
  }) => throw UnimplementedError();

  @override
  Future<List<ImageSetImage>> copyImagesIn(
    String libraryId,
    String imageSetId,
    List<String> sourcePaths,
  ) => throw UnimplementedError();

  @override
  Future<void> deleteImagesOnDisk(
    String libraryId,
    String imageSetId,
    List<String> imageIds,
  ) => throw UnimplementedError();
}

void main() {
  test('openSession title uses Image set display name, not first page filename',
      () async {
    const ImageSet set = ImageSet(
      imageSetId: 'a',
      libraryId: 'lib',
      relativePath: 'alpha',
      name: 'Night Gallery',
      isRoot: false,
    );
    const ImageSetImage page = ImageSetImage(
      imageSetImageId: 'i1',
      imageSetId: 'a',
      libraryId: 'lib',
      carrierRelativePath: 'alpha/1.png',
      memberPath: '',
      carrierKind: 'loose',
      name: '1.png',
    );
    final ImageSetReadPortAdapter adapter = ImageSetReadPortAdapter(
      _Repo(sets: <ImageSet>[set], pages: <ImageSetImage>[page]),
      const _NoArtworks(),
    );

    final session = await adapter.openSession(
      libraryId: 'lib',
      imageSetId: 'a',
      startIndex: 0,
    );

    expect(session.title, 'Night Gallery');
    expect(session.pages.single.name, '1.png');
  });

  test('artwork scope keeps Artwork page order and titles by artwork', () async {
    const ImageSet set = ImageSet(
      imageSetId: 'a',
      libraryId: 'lib',
      relativePath: 'a',
      name: 'Night Gallery',
      isRoot: false,
    );
    ImageSetImage page(String id) => ImageSetImage(
      imageSetImageId: id,
      imageSetId: 'a',
      libraryId: 'lib',
      carrierRelativePath: '$id.png',
      memberPath: '',
      carrierKind: 'loose',
      name: '$id.png',
    );
    final ImageSetReadPortAdapter adapter = ImageSetReadPortAdapter(
      _Repo(
        sets: <ImageSet>[set],
        pages: <ImageSetImage>[page('p1'), page('p2'), page('p3')],
      ),
      const _StaticArtworks(<ImageSetArtwork>[
        ImageSetArtwork(
          artworkId: 'w',
          title: 'Work W',
          pageImageIds: <String>['p3', 'p1'],
        ),
      ]),
    );

    final session = await adapter.openSession(
      libraryId: 'lib',
      imageSetId: 'a',
      startIndex: 0,
      artworkId: 'w',
    );

    expect(session.title, 'Work W');
    expect(session.pages.map((p) => p.imageSetImageId), <String>['p3', 'p1']);
    expect(session.startIndex, 0);
  });
}

class _NoArtworks implements ImageSetArtworkPort {
  const _NoArtworks();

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
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async {}

  @override
  Future<String> splitArtwork({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async => 'split-$artworkId';

  @override
  Future<void> moveArtworkPages({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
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

class _StaticArtworks extends _NoArtworks {
  const _StaticArtworks(this._artworks);

  final List<ImageSetArtwork> _artworks;

  @override
  Future<List<ImageSetArtwork>> listArtworks({
    required String libraryId,
    required String imageSetId,
  }) async => _artworks;
}
