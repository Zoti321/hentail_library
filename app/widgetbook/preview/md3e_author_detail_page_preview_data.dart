import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';

/// Widgetbook / Lab 用 Author detail 示例。
abstract final class Md3eAuthorDetailPagePreviewData {
  static AuthorDetail emptyHeader() => const AuthorDetail(
    id: 101,
    name: '未设置形象的作者',
    verified: false,
    links: <AuthorLink>[],
    tags: <AuthorFacetCount>[],
    parodies: <AuthorFacetCount>[],
    characters: <AuthorFacetCount>[],
    topComics: <AuthorTopComic>[],
    comicCount: 0,
    image: (
      avatarSource: AuthorImageSource.none,
      backgroundSource: AuthorImageSource.none,
    ),
  );

  static AuthorDetail populatedVerified() => const AuthorDetail(
    id: 102,
    name: '示例创作者',
    verified: true,
    links: <AuthorLink>[
      (
        id: 1,
        platform: AuthorLinkPlatform.pixiv,
        url: 'https://www.pixiv.net/users/42',
        sortKey: 0,
      ),
      (
        id: 2,
        platform: AuthorLinkPlatform.x,
        url: 'https://x.com/example',
        sortKey: 1,
      ),
      (
        id: 3,
        platform: AuthorLinkPlatform.patreon,
        url: 'https://www.patreon.com/c/example',
        sortKey: 2,
      ),
      (
        id: 4,
        platform: AuthorLinkPlatform.fanbox,
        url: 'https://example.fanbox.cc/',
        sortKey: 3,
      ),
      (
        id: 5,
        platform: AuthorLinkPlatform.discord,
        url: 'https://discord.com/users/1',
        sortKey: 4,
      ),
      (
        id: 6,
        platform: AuthorLinkPlatform.other,
        url: 'https://example.com/portfolio',
        sortKey: 5,
      ),
    ],
    tags: <AuthorFacetCount>[
      (name: '原创', attachmentCount: 3),
    ],
    parodies: <AuthorFacetCount>[
      (name: '示例作品', attachmentCount: 2),
    ],
    characters: <AuthorFacetCount>[],
    topComics: <AuthorTopComic>[
      (comicId: '1', title: '示例漫画 A'),
      (comicId: '2', title: '示例漫画 B'),
    ],
    comicCount: 2,
    image: (
      avatarSource: AuthorImageSource.none,
      backgroundSource: AuthorImageSource.none,
    ),
  );

  /// 已设置头像 + 横幅（Lab 用假字节加载）。
  static AuthorDetail populatedWithImages() => const AuthorDetail(
    id: 103,
    name: '已上传形象的创作者',
    verified: true,
    links: <AuthorLink>[
      (
        id: 1,
        platform: AuthorLinkPlatform.pixiv,
        url: 'https://www.pixiv.net/users/42',
        sortKey: 0,
      ),
      (
        id: 2,
        platform: AuthorLinkPlatform.x,
        url: 'https://x.com/example',
        sortKey: 1,
      ),
    ],
    tags: <AuthorFacetCount>[],
    parodies: <AuthorFacetCount>[],
    characters: <AuthorFacetCount>[],
    topComics: <AuthorTopComic>[],
    comicCount: 0,
    image: (
      avatarSource: AuthorImageSource.userUploaded,
      backgroundSource: AuthorImageSource.userUploaded,
    ),
  );
}
