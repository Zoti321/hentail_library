import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/src/rust/api/comic_collection.dart' as rust;

/// Comic collection FRB thin wrapper.
class ComicCollectionFrbAdapter {
  const ComicCollectionFrbAdapter();

  Future<List<rust.ComicCollectionFrbDto>> listForLibrary(String libraryId) =>
      guardFrb(
        () => rust.listComicCollectionsFrb(libraryId: libraryId),
        fallbackMessage: '读取合集失败',
      );

  Future<rust.ComicCollectionFrbDto> get({
    required String libraryId,
    required String collectionId,
  }) => guardFrb(
    () => rust.getComicCollectionFrb(
      libraryId: libraryId,
      collectionId: collectionId,
    ),
    fallbackMessage: '读取合集失败',
  );

  Future<rust.ComicCollectionFrbDto> create({
    required String libraryId,
    required String name,
  }) => guardFrb(
    () => rust.createComicCollectionFrb(libraryId: libraryId, name: name),
    fallbackMessage: '创建合集失败',
  );

  Future<void> rename({
    required String libraryId,
    required String collectionId,
    required String name,
  }) => guardFrb(
    () => rust.renameComicCollectionFrb(
      libraryId: libraryId,
      collectionId: collectionId,
      name: name,
    ),
    fallbackMessage: '重命名合集失败',
  );

  Future<void> delete({
    required String libraryId,
    required String collectionId,
  }) => guardFrb(
    () => rust.deleteComicCollectionFrb(
      libraryId: libraryId,
      collectionId: collectionId,
    ),
    fallbackMessage: '删除合集失败',
  );

  Future<void> addMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) => guardFrb(
    () => rust.addComicCollectionMembersFrb(
      libraryId: libraryId,
      collectionId: collectionId,
      comicIds: comicIds,
    ),
    fallbackMessage: '添加合集成员失败',
  );

  Future<void> removeMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) => guardFrb(
    () => rust.removeComicCollectionMembersFrb(
      libraryId: libraryId,
      collectionId: collectionId,
      comicIds: comicIds,
    ),
    fallbackMessage: '移除合集成员失败',
  );

  Future<void> reorderMembers({
    required String libraryId,
    required String collectionId,
    required List<String> orderedIds,
  }) => guardFrb(
    () => rust.reorderComicCollectionMembersFrb(
      libraryId: libraryId,
      collectionId: collectionId,
      orderedIds: orderedIds,
    ),
    fallbackMessage: '重排合集成员失败',
  );
}
