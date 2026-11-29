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
