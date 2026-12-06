import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:test/test.dart';

void main() {
  group('parseAuthorLinkUrl', () {
    test('accepts absolute http(s) other-host urls with a host', () {
      expect(
        parseAuthorLinkUrl('https://example.com/artist'),
        isA<AuthorLinkUrlOk>()
            .having(
              (AuthorLinkUrlOk r) => r.platform,
              'platform',
              AuthorLinkPlatform.other,
            )
            .having(
              (AuthorLinkUrlOk r) => r.url,
              'url',
              'https://example.com/artist',
            ),
      );
      expect(
        parseAuthorLinkUrl('  http://blog.example.org/x  '),
        isA<AuthorLinkUrlOk>().having(
          (AuthorLinkUrlOk r) => r.platform,
          'platform',
          AuthorLinkPlatform.other,
        ),
      );
    });

    test('rejects empty, non-http, and hostless urls', () {
      expect(
        parseAuthorLinkUrl(''),
        isA<AuthorLinkUrlInvalid>().having(
          (AuthorLinkUrlInvalid r) => r.issue,
          'issue',
          AuthorLinkUrlIssue.empty,
        ),
      );
      expect(
        parseAuthorLinkUrl('   '),
        isA<AuthorLinkUrlInvalid>().having(
          (AuthorLinkUrlInvalid r) => r.issue,
          'issue',
          AuthorLinkUrlIssue.empty,
        ),
      );
      expect(
        parseAuthorLinkUrl('ftp://example.com/a'),
        isA<AuthorLinkUrlInvalid>().having(
          (AuthorLinkUrlInvalid r) => r.issue,
          'issue',
          AuthorLinkUrlIssue.notHttp,
        ),
      );
      expect(
        parseAuthorLinkUrl('not a url'),
        isA<AuthorLinkUrlInvalid>().having(
          (AuthorLinkUrlInvalid r) => r.issue,
          'issue',
          AuthorLinkUrlIssue.notHttp,
        ),
      );
      expect(
        parseAuthorLinkUrl('https:///path'),
        isA<AuthorLinkUrlInvalid>().having(
          (AuthorLinkUrlInvalid r) => r.issue,
          'issue',
          AuthorLinkUrlIssue.missingHost,
        ),
      );
    });

    test(
      'accepts creative profile shapes and rejects non-profile creative urls',
      () {
        expect(
          parseAuthorLinkUrl('https://www.pixiv.net/users/42'),
          isA<AuthorLinkUrlOk>().having(
            (AuthorLinkUrlOk r) => r.platform,
            'platform',
            AuthorLinkPlatform.pixiv,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://www.pixiv.net/artworks/42'),
          isA<AuthorLinkUrlInvalid>().having(
            (AuthorLinkUrlInvalid r) => r.issue,
            'issue',
            AuthorLinkUrlIssue.invalidCreativeProfile,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://x.com/handle'),
          isA<AuthorLinkUrlOk>().having(
            (AuthorLinkUrlOk r) => r.platform,
            'platform',
            AuthorLinkPlatform.x,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://x.com/handle/status/42'),
          isA<AuthorLinkUrlInvalid>().having(
            (AuthorLinkUrlInvalid r) => r.issue,
            'issue',
            AuthorLinkUrlIssue.invalidCreativeProfile,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://www.patreon.com/c/creator'),
          isA<AuthorLinkUrlOk>().having(
            (AuthorLinkUrlOk r) => r.platform,
            'platform',
            AuthorLinkPlatform.patreon,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://www.patreon.com/posts/42'),
          isA<AuthorLinkUrlInvalid>().having(
            (AuthorLinkUrlInvalid r) => r.issue,
            'issue',
            AuthorLinkUrlIssue.invalidCreativeProfile,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://maker.fanbox.cc/'),
          isA<AuthorLinkUrlOk>().having(
            (AuthorLinkUrlOk r) => r.platform,
            'platform',
            AuthorLinkPlatform.fanbox,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://www.fanbox.cc/'),
          isA<AuthorLinkUrlInvalid>().having(
            (AuthorLinkUrlInvalid r) => r.issue,
            'issue',
            AuthorLinkUrlIssue.invalidCreativeProfile,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://discord.gg/example'),
          isA<AuthorLinkUrlOk>().having(
            (AuthorLinkUrlOk r) => r.platform,
            'platform',
            AuthorLinkPlatform.discord,
          ),
        );
        expect(
          parseAuthorLinkUrl('https://discord.com/channels/1/2'),
          isA<AuthorLinkUrlInvalid>().having(
            (AuthorLinkUrlInvalid r) => r.issue,
            'issue',
            AuthorLinkUrlIssue.invalidCreativeProfile,
          ),
        );
      },
    );
  });

  group('normalizeAuthorDisplayName', () {
    test('trims and rejects empty or whitespace-only names', () {
      expect(normalizeAuthorDisplayName('  Alice  '), 'Alice');
      expect(normalizeAuthorDisplayName(''), isNull);
      expect(normalizeAuthorDisplayName('   '), isNull);
    });
  });
}
