import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';

import 'dart:typed_data';

import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/comic_metadata/public.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hentai_library/features/library_admin/public.dart';

final authorDetailProvider = FutureProvider.autoDispose
    .family<AuthorDetail?, int>((Ref ref, int authorId) async {
      ref.listen<LibraryRevisionState>(libraryRevisionStateProvider, (
        LibraryRevisionState? previous,
        LibraryRevisionState next,
      ) {
        if (previous?.revision != next.revision && ref.mounted) {
          ref.invalidateSelf();
        }
      });
      final LibraryComicBrowsePreferences filters = await ref.watch(
        libraryComicFiltersProvider.future,
      );
      return ref
          .read(authorRepoProvider)
          .getDetail(
            authorId: authorId,
            showR18: filters.ageRestriction.comicShowR18(),
          );
    });

typedef AuthorImageRequest = ({int authorId, AuthorImageSlot slot});

Future<AuthorImageSource?> _authorImageSource(
  Ref ref,
  AuthorImageRequest request,
) {
  return ref.watch(
    authorDetailProvider(request.authorId).selectAsync(
      (AuthorDetail? detail) => detail?.image.sourceFor(request.slot),
    ),
  );
}

/// Author image 缩略图；slot 来源变化时随详情 revision 重取。
final authorImageThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, AuthorImageRequest>((
      Ref ref,
      AuthorImageRequest request,
    ) async {
      final AuthorRepository repo = ref.read(authorRepoProvider);
      final AuthorImageSource? source = await _authorImageSource(ref, request);
      if (source == null ||
          source == AuthorImageSource.none ||
          !ref.mounted) {
        return null;
      }
      return repo.loadImageThumbnail(
        authorId: request.authorId,
        slot: request.slot,
      );
    });

/// Author image 高清字节；slot 来源变化（上传/清除）时随详情 revision 重取。
final authorImageProvider = FutureProvider.autoDispose
    .family<Uint8List?, AuthorImageRequest>((
      Ref ref,
      AuthorImageRequest request,
    ) async {
      final AuthorRepository repo = ref.read(authorRepoProvider);
      final AuthorImageSource? source = await _authorImageSource(ref, request);
      if (source == null ||
          source == AuthorImageSource.none ||
          !ref.mounted) {
        return null;
      }
      return repo.loadImage(authorId: request.authorId, slot: request.slot);
    });

class AuthorDetailCommands {
  AuthorDetailCommands(this._ref);

  final Ref _ref;

  Future<int?> idByName(String name) async {
    final List<Author> authors = await _ref.read(authorRepoProvider).listAll();
    for (final Author author in authors) {
      if (author.name == name && author.id != null) {
        return author.id;
      }
    }
    return null;
  }

  Future<void> rename({required int authorId, required String newName}) async {
    await _ref.read(authorRepoProvider).renameById(authorId, newName);
    if (_ref.mounted) {
      _ref.invalidate(authorDetailProvider(authorId));
    }
  }

  Future<void> addLink({
    required int authorId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {
    await _ref
        .read(authorRepoProvider)
        .addLink(authorId: authorId, platform: platform, url: url);
    _ref.invalidate(authorDetailProvider(authorId));
  }

  Future<void> updateLink({
    required int authorId,
    required int linkId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {
    await _ref
        .read(authorRepoProvider)
        .updateLink(linkId: linkId, platform: platform, url: url);
    _ref.invalidate(authorDetailProvider(authorId));
  }

  Future<void> deleteLink({required int authorId, required int linkId}) async {
    await _ref
        .read(authorRepoProvider)
        .deleteLink(authorId: authorId, linkId: linkId);
    _ref.invalidate(authorDetailProvider(authorId));
  }

  /// 一次提交显示名与链接增删；成功后只刷新该 Author detail。
  Future<void> saveEdit({
    required int authorId,
    required String currentName,
    required String newName,
    required List<int> originalLinkIds,
    required List<int> keptLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> addedLinks,
  }) async {
    final AuthorRepository repo = _ref.read(authorRepoProvider);
    final String trimmed = newName.trim();
    if (trimmed != currentName) {
      await repo.renameById(authorId, trimmed);
    }
    for (final int linkId in originalLinkIds) {
      if (!keptLinkIds.contains(linkId)) {
        await repo.deleteLink(authorId: authorId, linkId: linkId);
      }
    }
    for (final ({AuthorLinkPlatform platform, String url}) link in addedLinks) {
      await repo.addLink(
        authorId: authorId,
        platform: link.platform,
        url: link.url,
      );
    }
    if (_ref.mounted) {
      _ref.invalidate(authorDetailProvider(authorId));
    }
  }

  Future<void> setImage({
    required int authorId,
    required AuthorImageSlot slot,
    required Uint8List bytes,
  }) async {
    await _ref
        .read(authorRepoProvider)
        .setImage(authorId: authorId, slot: slot, bytes: bytes);
    _ref.invalidate(authorDetailProvider(authorId));
  }

  Future<void> clearImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async {
    await _ref
        .read(authorRepoProvider)
        .clearImage(authorId: authorId, slot: slot);
    _ref.invalidate(authorDetailProvider(authorId));
  }
}

final authorDetailCommandsProvider = Provider<AuthorDetailCommands>((Ref ref) {
  return AuthorDetailCommands(ref);
});
