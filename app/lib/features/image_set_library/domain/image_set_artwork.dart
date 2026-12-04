import 'package:hentai_library/features/image_set_library/domain/image_set_artwork_metadata_form.dart';

/// Artwork 投影（ADR-0079）：Core 列出的非回收页与外链。
///
/// 元数据草稿编辑态在 [ImageSetArtworkMetadataForm]；
/// 应用/差异在本实体（[metadataDiffAgainst]）。Facet 由调用方传入当前投影。
class ImageSetArtwork {
  const ImageSetArtwork({
    required this.artworkId,
    required this.title,
    required this.pageImageIds,
    this.links = const <String>[],
  });

  final String artworkId;
  final String title;
  final List<String> pageImageIds;
  final List<String> links;

  /// Cover = first non-trashed page (ADR-0079; Core guarantees non-empty).
  String get coverImageId => pageImageIds.first;

  /// 相对本实体与当前 facets 的同步差异。
  ImageSetArtworkMetadataDraftDiff metadataDiffAgainst(
    ImageSetArtworkMetadataForm draft, {
    required ImageSetArtworkFacets currentFacets,
  }) {
    final ImageSetArtworkMetadataForm ready = draft.normalized;
    final ImageSetArtworkMetadataFormValidation validation = ready.validate();
    if (!validation.isValid) {
      return ImageSetArtworkMetadataDraftInvalid(validation);
    }

    final String? titlePatch = ready.title != title ? ready.title : null;
    final List<String>? linksPatch = !_sameOrderedStrings(ready.links, links)
        ? ready.links
        : null;
    final ImageSetArtworkFacets? facetsPatch =
        !_sameFacets(ready.facets, currentFacets)
        ? ImageSetArtworkFacets(
            tags: List<String>.unmodifiable(ready.facets.tags),
            parodies: List<String>.unmodifiable(ready.facets.parodies),
            characters: List<String>.unmodifiable(ready.facets.characters),
          )
        : null;

    if (titlePatch == null && linksPatch == null && facetsPatch == null) {
      return const ImageSetArtworkMetadataDraftUnchanged();
    }
    return ImageSetArtworkMetadataDraftChanges(
      title: titlePatch,
      links: linksPatch,
      facets: facetsPatch,
    );
  }
}

/// Image set 回收站区域的一行：Artwork 整体回收，或其中有被回收的页（ADR-0079 §10）。
class TrashedArtworkEntry {
  const TrashedArtworkEntry({
    required this.artworkId,
    required this.title,
    required this.artworkTrashed,
    required this.trashedPageImageIds,
  });

  final String artworkId;
  final String title;

  /// Artwork 自身在回收站：恢复 / 彻底删除在 Artwork 级别执行。
  final bool artworkTrashed;

  /// 回收的页：Artwork 回收时为其全部页，否则仅被回收的页。
  final List<String> trashedPageImageIds;
}

/// Artwork facets: Tag / Parody / Character only (ADR-0079 §6; no Author).
class ImageSetArtworkFacets {
  const ImageSetArtworkFacets({
    this.tags = const <String>[],
    this.parodies = const <String>[],
    this.characters = const <String>[],
  });

  static const ImageSetArtworkFacets empty = ImageSetArtworkFacets();

  final List<String> tags;
  final List<String> parodies;
  final List<String> characters;
}

bool _sameOrderedStrings(List<String> a, List<String> b) {
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

bool _sameFacets(ImageSetArtworkFacets a, ImageSetArtworkFacets b) {
  return _sameOrderedStrings(a.tags, b.tags) &&
      _sameOrderedStrings(a.parodies, b.parodies) &&
      _sameOrderedStrings(a.characters, b.characters);
}

abstract class ImageSetArtworkPort {
  Future<List<ImageSetArtwork>> listArtworks({
    required String libraryId,
    required String imageSetId,
  });

  /// Artworks hidden from the default listing (trashed, or every page trashed).
  Future<int> countTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  });

  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  });

  /// Artwork trash area: Artworks with something trashed (Artwork-level or page-level).
  Future<List<TrashedArtworkEntry>> listTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  });

  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  });

  /// Irreversible: removes rows and the page files on disk.
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  });

  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  });

  /// Irreversible: removes rows and the page files on disk.
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  });

  /// Pages leave [artworkId] into a new Artwork that copies its Tag/Parody/Character; returns the new id.
  Future<String> splitArtwork({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  });

  /// Pages move into [toArtworkId]; an emptied source is removed and its facets merge into the target.
  Future<void> moveArtworkPages({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
  });

  /// Pages and facet bindings of [sourceArtworkIds] move into [targetArtworkId]; sources are removed.
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  });

  Future<ImageSetArtworkFacets> getArtworkFacets({
    required String libraryId,
    required String artworkId,
  });

  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  });

  Future<void> updateArtworkLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  });

  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  });
}
