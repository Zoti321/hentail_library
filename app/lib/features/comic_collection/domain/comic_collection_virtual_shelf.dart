import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';

typedef ComicCollectionVirtualShelfEntry = ({
  String libraryId,
  String libraryName,
  ComicUserCollection collection,
});

/// Cross-library read-only aggregation (caller supplies comic libraries only).
List<ComicCollectionVirtualShelfEntry> buildComicCollectionsVirtualShelf({
  required List<({String libraryId, String libraryName})> comicLibraries,
  required Map<String, List<ComicUserCollection>> collectionsByLibraryId,
}) {
  final List<ComicCollectionVirtualShelfEntry> out =
      <ComicCollectionVirtualShelfEntry>[];
  for (final ({String libraryId, String libraryName}) library
      in comicLibraries) {
    final List<ComicUserCollection>? collections =
        collectionsByLibraryId[library.libraryId];
    if (collections == null || collections.isEmpty) {
      continue;
    }
    for (final ComicUserCollection collection in collections) {
      out.add((
        libraryId: library.libraryId,
        libraryName: library.libraryName,
        collection: collection,
      ));
    }
  }
  return out;
}
