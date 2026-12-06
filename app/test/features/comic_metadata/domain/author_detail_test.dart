import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:test/test.dart';

void main() {
  test('hasUserImage is true only for user-uploaded slots', () {
    const AuthorImageRef image = (
      avatarSource: AuthorImageSource.userUploaded,
      backgroundSource: AuthorImageSource.none,
    );

    expect(image.hasUserImage(AuthorImageSlot.avatar), isTrue);
    expect(image.hasUserImage(AuthorImageSlot.background), isFalse);
  });

  test('detectAuthorLinkPlatform maps known creative hosts', () {
    expect(
      detectAuthorLinkPlatform('https://www.pixiv.net/users/1'),
      AuthorLinkPlatform.pixiv,
    );
    expect(
      detectAuthorLinkPlatform('https://x.com/name'),
      AuthorLinkPlatform.x,
    );
    expect(
      detectAuthorLinkPlatform('https://example.com/a'),
      AuthorLinkPlatform.other,
    );
  });
}
