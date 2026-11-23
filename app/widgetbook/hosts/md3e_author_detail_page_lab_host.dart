import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_repository.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_layout.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_edit/author_edit_form.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/author_link_providers.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:riverpod/misc.dart' show Override;

import '../preview/md3e_author_detail_page_preview_data.dart';

/// 1×1 PNG（红）；Lab 假图，免 FRB。
final Uint8List _kLabPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE, 0x00, 0x00, 0x00,
  0x0C, 0x49, 0x44, 0x41, 0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
  0x00, 0x03, 0x01, 0x01, 0x00, 0x18, 0xDD, 0x8D, 0xB4, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// Lab / Widgetbook：Author detail layout with fake repo (no FRB).
class AuthorDetailPageLabHost extends StatelessWidget {
  const AuthorDetailPageLabHost({
    super.key,
    this.detail,
    this.imageBytes,
    this.onBack,
  });

  final AuthorDetail? detail;
  final Uint8List? imageBytes;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final AuthorDetail resolved =
        detail ?? Md3eAuthorDetailPagePreviewData.populatedVerified();
    return ProviderScope(
      overrides: <Override>[
        authorRepoProvider.overrideWithValue(
          _LabAuthorRepository(imageBytes: imageBytes),
        ),
        openAuthorLinkCommandProvider.overrideWithValue((_) async {}),
      ],
      child: AuthorDetailLayout(
        detail: resolved,
        onBack: onBack ?? () {},
      ),
    );
  }
}

/// Lab：Author 编辑表单（用 viewport addon 看窄全屏 / 宽弹窗布局）。
class AuthorEditFormLabHost extends StatelessWidget {
  const AuthorEditFormLabHost({super.key, this.detail});

  final AuthorDetail? detail;

  @override
  Widget build(BuildContext context) {
    final AuthorDetail resolved =
        detail ?? Md3eAuthorDetailPagePreviewData.populatedVerified();
    return ProviderScope(
      overrides: <Override>[
        authorRepoProvider.overrideWithValue(const _LabAuthorRepository()),
      ],
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: AuthorEditForm(detail: resolved),
          ),
        ),
      ),
    );
  }
}

class _LabAuthorRepository implements AuthorRepository {
  const _LabAuthorRepository({this.imageBytes});

  final Uint8List? imageBytes;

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
  }) async => imageBytes;

  @override
  Future<Uint8List?> loadImageThumbnail({
    required int authorId,
    required AuthorImageSlot slot,
  }) async => imageBytes;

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

/// Lab 假图字节（公开给 preview data / stories）。
Uint8List authorDetailLabImageBytes() => _kLabPng;
