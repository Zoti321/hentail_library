import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:hentai_library/features/comic_metadata/infrastructure/mappers/author_frb_mapper.dart';
import 'package:hentai_library/src/rust/api/author.dart' as rust_author;

/// Author FRB 薄封装（owner：`src/rust/api/author.dart`）。
class AuthorFrbAdapter {
  const AuthorFrbAdapter();

  Future<List<rust_author.AuthorIdentityFrbDto>> listAll() =>
      guardFrb(rust_author.listAllAuthorsFrb, fallbackMessage: '读取作者列表失败');

  Future<void> renameById(int authorId, String newName) => guardFrb(
    () => rust_author.renameAuthorByIdFrb(
      authorId: _toI64(authorId),
      newName: newName,
    ),
    fallbackMessage: '重命名作者失败',
  );

  Stream<List<rust_author.AuthorIdentityFrbDto>> watchAll() => guardFrbStream(
    () => rust_author.watchAuthorsFrb(),
    fallbackMessage: '监听作者列表失败',
  );

  Future<rust_author.AuthorDetailFrbDto?> getDetail({
    required int authorId,
    required bool showR18,
  }) => guardFrb(
    () => rust_author.getAuthorDetailFrb(
      authorId: _toI64(authorId),
      showR18: showR18,
    ),
    fallbackMessage: '读取作者详情失败',
  );

  Future<rust_author.AuthorImageRefFrbDto> resolveImage({
    required int authorId,
  }) => guardFrb(
    () => rust_author.resolveAuthorImageFrb(authorId: _toI64(authorId)),
    fallbackMessage: '读取作者图片失败',
  );

  Future<Uint8List?> loadImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) => guardFrb(
    () => rust_author.loadAuthorImageFrb(
      authorId: _toI64(authorId),
      slot: mapAuthorImageSlotToFrb(slot),
    ),
    fallbackMessage: '读取作者图片高清图失败',
  );

  Future<Uint8List?> loadImageThumbnail({
    required int authorId,
    required AuthorImageSlot slot,
  }) => guardFrb(
    () => rust_author.loadAuthorImageThumbnailFrb(
      authorId: _toI64(authorId),
      slot: mapAuthorImageSlotToFrb(slot),
    ),
    fallbackMessage: '读取作者图片缩略图失败',
  );

  Future<void> setImage({
    required int authorId,
    required AuthorImageSlot slot,
    required Uint8List bytes,
  }) => guardFrb(
    () => rust_author.setAuthorImageFrb(
      authorId: _toI64(authorId),
      slot: mapAuthorImageSlotToFrb(slot),
      bytes: bytes,
    ),
    fallbackMessage: '设置作者图片失败',
  );

  Future<void> clearImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) => guardFrb(
    () => rust_author.clearAuthorImageFrb(
      authorId: _toI64(authorId),
      slot: mapAuthorImageSlotToFrb(slot),
    ),
    fallbackMessage: '清除作者图片失败',
  );

  Future<rust_author.AuthorLinkFrbDto> addLink({
    required int authorId,
    required rust_author.AuthorLinkPlatformFrb platform,
    required String url,
  }) => guardFrb(
    () => rust_author.addAuthorLinkFrb(
      authorId: _toI64(authorId),
      platform: platform,
      url: url,
    ),
    fallbackMessage: '添加作者链接失败',
  );

  Future<void> updateLink({
    required int linkId,
    required rust_author.AuthorLinkPlatformFrb platform,
    required String url,
  }) => guardFrb(
    () => rust_author.updateAuthorLinkFrb(
      linkId: _toI64(linkId),
      platform: platform,
      url: url,
    ),
    fallbackMessage: '更新作者链接失败',
  );

  Future<void> deleteLink({required int authorId, required int linkId}) =>
      guardFrb(
        () => rust_author.deleteAuthorLinkFrb(
          authorId: _toI64(authorId),
          linkId: _toI64(linkId),
        ),
        fallbackMessage: '删除作者链接失败',
      );

  Future<void> applyDetailEdit({
    required int authorId,
    String? newName,
    required List<int> deleteLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> newLinks,
  }) => guardFrb(
    () => rust_author.applyAuthorDetailEditFrb(
      authorId: _toI64(authorId),
      newName: newName,
      deleteLinkIds: Int64List.fromList(deleteLinkIds),
      newLinks: <rust_author.AuthorLinkInputFrbDto>[
        for (final ({AuthorLinkPlatform platform, String url}) link in newLinks)
          rust_author.AuthorLinkInputFrbDto(
            platform: mapAuthorLinkPlatformToFrb(link.platform),
            url: link.url,
          ),
      ],
    ),
    fallbackMessage: '保存作者编辑失败',
  );
}

PlatformInt64 _toI64(int value) => PlatformInt64.parse(value.toString());
