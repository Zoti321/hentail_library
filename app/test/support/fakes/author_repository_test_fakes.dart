import 'dart:typed_data';

import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_repository.dart';

class EmptyAuthorRepository implements AuthorRepository {
  const EmptyAuthorRepository();

  @override
  Future<List<Author>> listAll() async => const <Author>[];

  @override
  Stream<List<Author>> watchAll() =>
      Stream<List<Author>>.value(const <Author>[]);

  @override
  Future<PagedResult<Author>> fetchPage(PageRequest request) async {
    return PagedResult<Author>(
      items: const <Author>[],
      totalCount: 0,
      page: request.page,
      pageSize: request.pageSize,
    );
  }

  @override
  Future<Author> add(Author author) async => author;

  @override
  Future<void> deleteByNames(List<String> names) async {}

  @override
  Future<void> rename(String oldName, String newName) async {}

  @override
  Future<void> renameById(int authorId, String newName) async {}

  @override
  Future<AuthorDetail?> getDetail({
    required int authorId,
    required bool showR18,
  }) async => null;

  @override
  Future<Uint8List?> loadImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async => null;

  @override
  Future<Uint8List?> loadImageThumbnail({
    required int authorId,
    required AuthorImageSlot slot,
  }) async => null;

  @override
  Future<void> setImage({
    required int authorId,
    required AuthorImageSlot slot,
    required Uint8List bytes,
  }) async {}

  @override
  Future<void> clearImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async {}

  @override
  Future<AuthorLink> addLink({
    required int authorId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {
    return (id: 1, platform: platform, url: url, sortKey: 0);
  }

  @override
  Future<void> updateLink({
    required int linkId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {}

  @override
  Future<void> deleteLink({required int authorId, required int linkId}) async {}

  @override
  Future<void> applyDetailEdit({
    required int authorId,
    String? newName,
    required List<int> deleteLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> newLinks,
  }) async {}
}
