import 'package:hentai_library/features/comic_collection/domain/comic_collection_repository.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/infrastructure/adapters/comic_collection_frb_adapter.dart';
import 'package:hentai_library/features/comic_collection/infrastructure/mappers/comic_collection_frb_mapper.dart';

class ComicCollectionRepositoryImpl implements ComicCollectionRepository {
  const ComicCollectionRepositoryImpl({ComicCollectionFrbAdapter? adapter})
    : _adapter = adapter ?? const ComicCollectionFrbAdapter();

  final ComicCollectionFrbAdapter _adapter;

  @override
  Future<List<ComicUserCollection>> listForLibrary(String libraryId) async {
    return (await _adapter.listForLibrary(libraryId))
        .map(comicUserCollectionFromFrb)
        .toList(growable: false);
  }

  @override
  Future<ComicUserCollection> get({
    required String libraryId,
    required String collectionId,
  }) async =>
      comicUserCollectionFromFrb(
        await _adapter.get(libraryId: libraryId, collectionId: collectionId),
      );

  @override
  Future<ComicUserCollection> create({
    required String libraryId,
    required String name,
  }) async =>
      comicUserCollectionFromFrb(
        await _adapter.create(libraryId: libraryId, name: name),
      );

  @override
  Future<void> rename({
    required String libraryId,
    required String collectionId,
    required String name,
  }) => _adapter.rename(
    libraryId: libraryId,
    collectionId: collectionId,
    name: name,
  );

  @override
  Future<void> delete({
    required String libraryId,
    required String collectionId,
  }) => _adapter.delete(libraryId: libraryId, collectionId: collectionId);

  @override
  Future<void> addMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) async {
    if (comicIds.isEmpty) {
      return;
    }
    await _adapter.addMembers(
      libraryId: libraryId,
      collectionId: collectionId,
      comicIds: comicIds,
    );
  }

  @override
  Future<void> removeMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) async {
    if (comicIds.isEmpty) {
      return;
    }
    await _adapter.removeMembers(
      libraryId: libraryId,
      collectionId: collectionId,
      comicIds: comicIds,
    );
  }

  @override
  Future<void> reorderMembers({
    required String libraryId,
    required String collectionId,
    required List<String> orderedIds,
  }) => _adapter.reorderMembers(
    libraryId: libraryId,
    collectionId: collectionId,
    orderedIds: orderedIds,
  );
}