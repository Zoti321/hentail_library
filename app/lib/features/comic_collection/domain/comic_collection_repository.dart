import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';

/// Comic user collections (FRB `comic_collection` API).
abstract class ComicCollectionRepository {
  Future<List<ComicUserCollection>> listForLibrary(String libraryId);

  Future<ComicUserCollection> get({
    required String libraryId,
    required String collectionId,
  });

  Future<ComicUserCollection> create({
    required String libraryId,
    required String name,
  });

  Future<void> rename({
    required String libraryId,
    required String collectionId,
    required String name,
  });

  Future<void> delete({
    required String libraryId,
    required String collectionId,
  });

  Future<void> addMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  });

  Future<void> removeMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  });

  Future<void> reorderMembers({
    required String libraryId,
    required String collectionId,
    required List<String> orderedIds,
  });
}
