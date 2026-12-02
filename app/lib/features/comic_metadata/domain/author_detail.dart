enum AuthorLinkPlatform { pixiv, x, patreon, fanbox, discord, other }

extension AuthorLinkPlatformX on AuthorLinkPlatform {
  bool get isCreative => this != AuthorLinkPlatform.other;
}

/// Author link URL 校验失败原因（纯本地，无网络）。
enum AuthorLinkUrlIssue { empty, notHttp, missingHost, invalidCreativeProfile }

/// [AuthorLinkUrlSpecification.parse] 的结果。
sealed class AuthorLinkUrlParseResult {
  const AuthorLinkUrlParseResult();
}

final class AuthorLinkUrlOk extends AuthorLinkUrlParseResult {
  const AuthorLinkUrlOk({required this.url, required this.platform});

  final String url;
  final AuthorLinkPlatform platform;
}

final class AuthorLinkUrlInvalid extends AuthorLinkUrlParseResult {
  const AuthorLinkUrlInvalid(this.issue);

  final AuthorLinkUrlIssue issue;
}

/// Author 链接 URL / 平台推断规约（纯本地，无网络）。
abstract final class AuthorLinkUrlSpecification {
  AuthorLinkUrlSpecification._();

  /// 规范化 Author 显示名；空白返回 null。
  static String? normalizeDisplayName(String raw) {
    final String trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// 按 URL 主机名推断作者链接平台；无法识别时为 [AuthorLinkPlatform.other]。
  static AuthorLinkPlatform detectPlatform(String url) {
    final Uri? uri = Uri.tryParse(url.trim());
    final String host = (uri?.host ?? '').toLowerCase();
    if (host.isEmpty) {
      return AuthorLinkPlatform.other;
    }
    bool matches(String domain) => host == domain || host.endsWith('.$domain');
    if (matches('fanbox.cc')) {
      return AuthorLinkPlatform.fanbox;
    }
    if (matches('pixiv.net')) {
      final String path = uri!.path.toLowerCase();
      return path.startsWith('/fanbox')
          ? AuthorLinkPlatform.fanbox
          : AuthorLinkPlatform.pixiv;
    }
    if (matches('x.com') || matches('twitter.com')) {
      return AuthorLinkPlatform.x;
    }
    if (matches('patreon.com')) {
      return AuthorLinkPlatform.patreon;
    }
    if (matches('discord.gg') ||
        matches('discord.com') ||
        matches('discordapp.com')) {
      return AuthorLinkPlatform.discord;
    }
    return AuthorLinkPlatform.other;
  }

  /// 纯校验 Author link：绝对 http(s)+host；Creative 主机须匹配资料页形状。
  static AuthorLinkUrlParseResult parse(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const AuthorLinkUrlInvalid(AuthorLinkUrlIssue.empty);
    }
    final String lower = trimmed.toLowerCase();
    if (!(lower.startsWith('http://') || lower.startsWith('https://'))) {
      return const AuthorLinkUrlInvalid(AuthorLinkUrlIssue.notHttp);
    }
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return const AuthorLinkUrlInvalid(AuthorLinkUrlIssue.missingHost);
    }
    final AuthorLinkPlatform platform = detectPlatform(trimmed);
    if (platform.isCreative && !_matchesCreativeProfileShape(platform, uri)) {
      return const AuthorLinkUrlInvalid(
        AuthorLinkUrlIssue.invalidCreativeProfile,
      );
    }
    return AuthorLinkUrlOk(url: trimmed, platform: platform);
  }
}

/// 兼容出口；新代码用 [AuthorLinkUrlSpecification.normalizeDisplayName]。
String? normalizeAuthorDisplayName(String raw) =>
    AuthorLinkUrlSpecification.normalizeDisplayName(raw);

/// 兼容出口；新代码用 [AuthorLinkUrlSpecification.detectPlatform]。
AuthorLinkPlatform detectAuthorLinkPlatform(String url) =>
    AuthorLinkUrlSpecification.detectPlatform(url);

/// 兼容出口；新代码用 [AuthorLinkUrlSpecification.parse]。
AuthorLinkUrlParseResult parseAuthorLinkUrl(String raw) =>
    AuthorLinkUrlSpecification.parse(raw);

bool _domainMatches(String host, String domain) {
  final String h = host.toLowerCase();
  return h == domain || h.endsWith('.$domain');
}

List<String> _pathSegments(Uri uri) => uri.pathSegments
    .where((String part) => part.isNotEmpty)
    .toList(growable: false);

final RegExp _xHandlePattern = RegExp(r'^[A-Za-z0-9_]{1,15}$');
final RegExp _digitsOnly = RegExp(r'^\d+$');

bool _validXHandle(String value) => _xHandlePattern.hasMatch(value);

bool _patreonCreatorPath(Uri uri, List<String> segments) {
  const Set<String> reserved = <String>{
    'posts',
    'post',
    'c',
    'user',
    'join',
    'login',
    'signup',
    'home',
    'explore',
    'search',
    'settings',
    'api',
    'about',
    'careers',
    'policy',
    'legal',
    'support',
    'help',
    'create',
    'stream',
    'downloads',
    'gift',
    'checkout',
    'billing',
    'membership',
  };
  return switch (segments) {
    ['c', _] => true,
    ['user'] => uri.queryParameters['u']?.isNotEmpty == true,
    [final String vanity] => !reserved.contains(vanity),
    _ => false,
  };
}

bool _discordProfileShape(Uri uri) {
  final String host = uri.host.toLowerCase();
  if (!(_domainMatches(host, 'discord.gg') ||
      _domainMatches(host, 'discord.com') ||
      _domainMatches(host, 'discordapp.com'))) {
    return false;
  }
  final List<String> segments = _pathSegments(uri);
  return switch (segments) {
    [_] => host == 'discord.gg' || host.endsWith('.discord.gg'),
    ['invite', _] => true,
    ['users', final String id] => _digitsOnly.hasMatch(id),
    _ => false,
  };
}

bool _matchesCreativeProfileShape(AuthorLinkPlatform platform, Uri uri) {
  final String host = uri.host.toLowerCase();
  final List<String> segments = _pathSegments(uri);
  return switch (platform) {
    AuthorLinkPlatform.pixiv =>
      _domainMatches(host, 'pixiv.net') &&
          switch (segments) {
            ['users', final String id, ...] => _digitsOnly.hasMatch(id),
            _ => false,
          },
    AuthorLinkPlatform.x =>
      (_domainMatches(host, 'x.com') || _domainMatches(host, 'twitter.com')) &&
          switch (segments) {
            [final String handle] => _validXHandle(handle),
            _ => false,
          },
    AuthorLinkPlatform.patreon =>
      _domainMatches(host, 'patreon.com') &&
          _patreonCreatorPath(uri, segments),
    AuthorLinkPlatform.fanbox =>
      (host.endsWith('.fanbox.cc') && host != 'www.fanbox.cc') ||
          (_domainMatches(host, 'pixiv.net') &&
              switch (segments) {
                ['fanbox', 'creator', _, ...] => true,
                _ => false,
              }),
    AuthorLinkPlatform.discord => _discordProfileShape(uri),
    AuthorLinkPlatform.other => true,
  };
}

enum AuthorImageSource { userUploaded, none }

/// Author image 的位置：头像或背景横幅。
enum AuthorImageSlot { avatar, background }

typedef AuthorLink = ({
  int id,
  AuthorLinkPlatform platform,
  String url,
  int sortKey,
});

typedef AuthorFacetCount = ({String name, int attachmentCount});

typedef AuthorTopComic = ({String comicId, String title});

typedef AuthorImageRef = ({
  AuthorImageSource avatarSource,
  AuthorImageSource backgroundSource,
});

extension AuthorImageRefSlot on AuthorImageRef {
  AuthorImageSource sourceFor(AuthorImageSlot slot) => switch (slot) {
    AuthorImageSlot.avatar => avatarSource,
    AuthorImageSlot.background => backgroundSource,
  };

  /// 该 slot 是否已有用户上传的 Author image。
  bool hasUserImage(AuthorImageSlot slot) =>
      sourceFor(slot) == AuthorImageSource.userUploaded;
}

extension AuthorLinkPlatformPriority on AuthorLinkPlatform {
  int get priority => switch (this) {
    AuthorLinkPlatform.pixiv => 0,
    AuthorLinkPlatform.x => 1,
    AuthorLinkPlatform.patreon => 2,
    AuthorLinkPlatform.fanbox => 3,
    AuthorLinkPlatform.discord => 4,
    AuthorLinkPlatform.other => 5,
  };
}

class AuthorDetail {
  const AuthorDetail({
    required this.id,
    required this.name,
    required this.verified,
    required this.links,
    required this.tags,
    required this.parodies,
    required this.characters,
    required this.topComics,
    required this.comicCount,
    required this.image,
  });

  final int id;
  final String name;
  final bool verified;
  final List<AuthorLink> links;
  final List<AuthorFacetCount> tags;
  final List<AuthorFacetCount> parodies;
  final List<AuthorFacetCount> characters;
  final List<AuthorTopComic> topComics;
  final int comicCount;
  final AuthorImageRef image;
}
