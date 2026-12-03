import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail_edit_form.dart';
import 'package:test/test.dart';

AuthorDetail _detail({
  String name = 'Alice',
  List<AuthorLink> links = const <AuthorLink>[],
}) {
  return AuthorDetail(
    id: 1,
    name: name,
    verified: false,
    links: links,
    tags: const <AuthorFacetCount>[],
    parodies: const <AuthorFacetCount>[],
    characters: const <AuthorFacetCount>[],
    topComics: const <AuthorTopComic>[],
    comicCount: 0,
    image: (
      avatarSource: AuthorImageSource.none,
      backgroundSource: AuthorImageSource.none,
    ),
  );
}

void main() {
  test('prepare rejects empty name', () {
    final AuthorDetailEditPrepareResult prepared =
        AuthorDetailEditForm.fromDetail(_detail()).copyWith(name: '  ').prepare();
    expect(
      prepared,
      isA<AuthorDetailEditPrepareInvalid>().having(
        (AuthorDetailEditPrepareInvalid r) => r.nameEmpty,
        'nameEmpty',
        isTrue,
      ),
    );
  });

  test('prepare absorbs pending URL into links', () {
    final AuthorDetailEditPrepareResult prepared =
        AuthorDetailEditForm.fromDetail(_detail()).prepare(
          pendingUrl: 'https://x.com/alice',
        );
    expect(
      prepared,
      isA<AuthorDetailEditPrepareReady>().having(
        (AuthorDetailEditPrepareReady r) => r.form.links.single.url,
        'url',
        'https://x.com/alice',
      ),
    );
  });

  test('editDiffAgainst rename only', () {
    final AuthorDetail detail = _detail();
    final AuthorDetailEditDiff diff = detail.editDiffAgainst(
      AuthorDetailEditForm.fromDetail(detail).copyWith(name: 'Carol'),
    );
    expect(
      diff,
      isA<AuthorDetailEditChanges>()
          .having(
            (AuthorDetailEditChanges c) => c.newName,
            'newName',
            'Carol',
          )
          .having(
            (AuthorDetailEditChanges c) => c.deleteLinkIds,
            'deleteLinkIds',
            isEmpty,
          )
          .having(
            (AuthorDetailEditChanges c) => c.addedLinks,
            'addedLinks',
            isEmpty,
          ),
    );
  });

  test('editDiffAgainst deletes and adds links', () {
    final AuthorDetail detail = _detail(
      links: <AuthorLink>[
        (
          id: 7,
          platform: AuthorLinkPlatform.other,
          url: 'https://example.com/7',
          sortKey: 0,
        ),
        (
          id: 8,
          platform: AuthorLinkPlatform.other,
          url: 'https://example.com/8',
          sortKey: 1,
        ),
      ],
    );
    final AuthorDetailEditForm form = AuthorDetailEditForm(
      name: detail.name,
      links: <AuthorEditLinkDraft>[
        (id: 8, platform: AuthorLinkPlatform.other, url: 'https://example.com/8'),
        (
          id: null,
          platform: AuthorLinkPlatform.x,
          url: 'https://x.com/carol',
        ),
      ],
    );
    final AuthorDetailEditDiff diff = detail.editDiffAgainst(form);
    expect(
      diff,
      isA<AuthorDetailEditChanges>()
          .having(
            (AuthorDetailEditChanges c) => c.deleteLinkIds,
            'deleteLinkIds',
            <int>[7],
          )
          .having(
            (AuthorDetailEditChanges c) => c.addedLinks.single.url,
            'added',
            'https://x.com/carol',
          ),
    );
  });

  test('editDiffAgainst unchanged', () {
    final AuthorDetail detail = _detail(
      links: <AuthorLink>[
        (
          id: 1,
          platform: AuthorLinkPlatform.other,
          url: 'https://example.com/1',
          sortKey: 0,
        ),
      ],
    );
    expect(
      detail.editDiffAgainst(AuthorDetailEditForm.fromDetail(detail)),
      isA<AuthorDetailEditUnchanged>(),
    );
  });
}
