/// Artwork inside an Image set, as listed by Core (non-trashed pages only, page order).
class ImageSetArtwork {
  const ImageSetArtwork({
    required this.artworkId,
    required this.title,
    required this.pageImageIds,
  });

  final String artworkId;
  final String title;
  final List<String> pageImageIds;

  /// Cover = first non-trashed page (ADR-0079; Core guarantees non-empty).
  String get coverImageId => pageImageIds.first;

  /// Page-count chip only when there is more than one non-trashed page.
  bool get showPageChip => pageImageIds.length > 1;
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
}
