import 'dart:typed_data';

import 'package:hentai_library/features/comic_metadata/domain/author.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';

/// Author 仓储：稳定身份字典、Author link、详情聚合与用户上传 Author image。
abstract class AuthorRepository {
  Future<List<Author>> listAll();

  Stream<List<Author>> watchAll();

  Future<PagedResult<Author>> fetchPage(PageRequest request);

  Future<Author> add(Author author);

  Future<void> deleteByNames(List<String> names);

  Future<void> rename(String oldName, String newName);

  Future<void> renameById(int authorId, String newName);

  Future<AuthorDetail?> getDetail({
    required int authorId,
    required bool showR18,
  });

  /// Author image 高清字节；`null` 表示该 slot 未设置。
  Future<Uint8List?> loadImage({
    required int authorId,
    required AuthorImageSlot slot,
  });

  /// Author image 缩略图 BLOB；`null` 表示该 slot 未设置。
  Future<Uint8List?> loadImageThumbnail({
    required int authorId,
    required AuthorImageSlot slot,
  });

  Future<void> setImage({
    required int authorId,
    required AuthorImageSlot slot,
    required Uint8List bytes,
  });

  Future<void> clearImage({
    required int authorId,
    required AuthorImageSlot slot,
  });

  Future<AuthorLink> addLink({
    required int authorId,
    required AuthorLinkPlatform platform,
    required String url,
  });

  Future<void> updateLink({
    required int linkId,
    required AuthorLinkPlatform platform,
    required String url,
  });

  Future<void> deleteLink({required int authorId, required int linkId});

  /// Rename + link delete/add in one Rust transaction.
  Future<void> applyDetailEdit({
    required int authorId,
    String? newName,
    required List<int> deleteLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> newLinks,
  });
}
