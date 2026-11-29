/// Artwork inside an Image set, as listed by Core (non-trashed pages only, page order).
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

  /// Page-count chip only when there is more than one non-trashed page.
  bool get showPageChip => pageImageIds.length > 1;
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

/// Artwork 外链上限与 URL 格式规则（ADR-0079 §5；Core 同步校验）。
abstract final class ArtworkLinkRules {
  static const int maxLinks = 50;

  static bool isValidUrl(String raw) {
    final Uri? uri = Uri.tryParse(raw.trim());
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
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
