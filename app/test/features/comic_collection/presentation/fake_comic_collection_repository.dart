import 'package:hentai_library/features/comic_collection/domain/comic_collection_repository.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';

class FakeComicCollectionRepository implements ComicCollectionRepository {
  FakeComicCollectionRepository({Map<String, List<ComicUserCollection>>? seed})
    : _byLibrary = seed ?? <String, List<ComicUserCollection>>{};

  final Map<String, List<ComicUserCollection>> _byLibrary;

  @override
  Future<void> addMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) async {}

  @override
  Future<ComicUserCollection> create({
    required String libraryId,
    required String name,
  }) async {
    final ComicUserCollection created = ComicUserCollection(
      collectionId: 'new',
      libraryId: libraryId,
      name: name,
      memberComicIds: const <String>[],
    );
    _byLibrary.putIfAbsent(libraryId, () => <ComicUserCollection>[]).add(
      created,
    );
    return created;
  }

  @override
  Future<void> delete({
    required String libraryId,
    required String collectionId,
  }) async {}

  @override
  Future<ComicUserCollection> get({
    required String libraryId,
    required String collectionId,
  }) async =>
      _byLibrary[libraryId]!.firstWhere(
        (ComicUserCollection c) => c.collectionId == collectionId,
      );

  @override
  Future<List<ComicUserCollection>> listForLibrary(String libraryId) async =>
      List<ComicUserCollection>.from(
        _byLibrary[libraryId] ?? const <ComicUserCollection>[],
      );

  @override
  Future<void> removeMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) async {}

  @override
  Future<void> rename({
    required String libraryId,
    required String collectionId,
    required String name,
  }) async {}

  @override
  Future<void> reorderMembers({
    required String libraryId,
    required String collectionId,
    required List<String> orderedIds,
  }) async {}
}