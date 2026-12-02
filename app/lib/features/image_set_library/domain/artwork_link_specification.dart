/// Artwork 外链解析规约（ADR-0079 §5；纯逻辑，与 Core 同形约束）。
abstract final class ArtworkLinkSpecification {
  ArtworkLinkSpecification._();

  static const int maxLinks = 50;

  /// 解析单条 URL；空白 / 非 http(s) / 无 host → invalid。
  static ArtworkLinkParse parse(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const ArtworkLinkInvalid(ArtworkLinkIssue.empty);
    }
    final Uri? uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return const ArtworkLinkInvalid(ArtworkLinkIssue.invalidUrl);
    }
    return ArtworkLinkOk(trimmed);
  }

  /// 向已有列表追加前的条数门闩。
  static bool canAcceptAnother(int currentCount) => currentCount < maxLinks;
}

enum ArtworkLinkIssue { empty, invalidUrl, limitReached }

sealed class ArtworkLinkParse {
  const ArtworkLinkParse();
}

final class ArtworkLinkOk extends ArtworkLinkParse {
  const ArtworkLinkOk(this.url);

  final String url;
}

final class ArtworkLinkInvalid extends ArtworkLinkParse {
  const ArtworkLinkInvalid(this.issue);

  final ArtworkLinkIssue issue;
}
