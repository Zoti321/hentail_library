import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';

/// Author 编辑草稿中的一条链接（已有链带 id；新增为 null）。
typedef AuthorEditLinkDraft = ({
  int? id,
  AuthorLinkPlatform platform,
  String url,
});

/// Author 显示名 + 链接列表编辑草稿。
///
/// 语义迁移（与实体求差异）在 [AuthorDetail.editDiffAgainst]；
/// 本类型只保留草稿编辑、[prepare]（校验 / 吸收 pending URL）与规范化。
final class AuthorDetailEditForm {
  const AuthorDetailEditForm({required this.name, required this.links});

  factory AuthorDetailEditForm.fromDetail(AuthorDetail detail) {
    return AuthorDetailEditForm(
      name: detail.name,
      links: <AuthorEditLinkDraft>[
        for (final AuthorLink link in detail.links)
          (id: link.id, platform: link.platform, url: link.url),
      ],
    );
  }

  final String name;
  final List<AuthorEditLinkDraft> links;

  AuthorDetailEditForm copyWith({
    String? name,
    List<AuthorEditLinkDraft>? links,
  }) {
    return AuthorDetailEditForm(
      name: name ?? this.name,
      links: links ?? this.links,
    );
  }

  /// 校验显示名；非空 pending URL 经 [AuthorLinkUrlSpecification] 解析后并入链接。
  AuthorDetailEditPrepareResult prepare({String pendingUrl = ''}) {
    final String? readyName = AuthorLinkUrlSpecification.normalizeDisplayName(
      name,
    );
    if (readyName == null) {
      return const AuthorDetailEditPrepareInvalid(nameEmpty: true);
    }

    List<AuthorEditLinkDraft> readyLinks = List<AuthorEditLinkDraft>.of(links);
    final String trimmedPending = pendingUrl.trim();
    if (trimmedPending.isNotEmpty) {
      switch (AuthorLinkUrlSpecification.parse(trimmedPending)) {
        case AuthorLinkUrlInvalid(:final AuthorLinkUrlIssue issue):
          return AuthorDetailEditPrepareInvalid(pendingUrlIssue: issue);
        case AuthorLinkUrlOk(
          :final String url,
          :final AuthorLinkPlatform platform,
        ):
          readyLinks = <AuthorEditLinkDraft>[
            ...readyLinks,
            (id: null, platform: platform, url: url),
          ];
      }
    }

    return AuthorDetailEditPrepareReady(
      AuthorDetailEditForm(name: readyName, links: readyLinks),
    );
  }
}

sealed class AuthorDetailEditPrepareResult {
  const AuthorDetailEditPrepareResult();
}

final class AuthorDetailEditPrepareInvalid
    extends AuthorDetailEditPrepareResult {
  const AuthorDetailEditPrepareInvalid({
    this.nameEmpty = false,
    this.pendingUrlIssue,
  });

  final bool nameEmpty;
  final AuthorLinkUrlIssue? pendingUrlIssue;
}

final class AuthorDetailEditPrepareReady extends AuthorDetailEditPrepareResult {
  const AuthorDetailEditPrepareReady(this.form);

  final AuthorDetailEditForm form;
}

sealed class AuthorDetailEditDiff {
  const AuthorDetailEditDiff();
}

final class AuthorDetailEditUnchanged extends AuthorDetailEditDiff {
  const AuthorDetailEditUnchanged();
}

/// 相对原 [AuthorDetail] 的保存补丁；`newName` 为 null 表示不改名。
final class AuthorDetailEditChanges extends AuthorDetailEditDiff {
  const AuthorDetailEditChanges({
    this.newName,
    required this.deleteLinkIds,
    required this.addedLinks,
  });

  final String? newName;
  final List<int> deleteLinkIds;
  final List<({AuthorLinkPlatform platform, String url})> addedLinks;
}

extension AuthorDetailEditDiffX on AuthorDetail {
  /// 相对已 [AuthorDetailEditForm.prepare] 的草稿求同步差异。
  AuthorDetailEditDiff editDiffAgainst(AuthorDetailEditForm ready) {
    final String? newName = ready.name != name ? ready.name : null;
    final List<int> originalIds = <int>[
      for (final AuthorLink link in links) link.id,
    ];
    final List<int> keptIds = <int>[
      for (final AuthorEditLinkDraft link in ready.links)
        if (link.id != null) link.id!,
    ];
    final List<int> deleteLinkIds = <int>[
      for (final int linkId in originalIds)
        if (!keptIds.contains(linkId)) linkId,
    ];
    final List<({AuthorLinkPlatform platform, String url})> addedLinks =
        <({AuthorLinkPlatform platform, String url})>[
          for (final AuthorEditLinkDraft link in ready.links)
            if (link.id == null) (platform: link.platform, url: link.url),
        ];

    if (newName == null && deleteLinkIds.isEmpty && addedLinks.isEmpty) {
      return const AuthorDetailEditUnchanged();
    }
    return AuthorDetailEditChanges(
      newName: newName,
      deleteLinkIds: deleteLinkIds,
      addedLinks: addedLinks,
    );
  }
}
