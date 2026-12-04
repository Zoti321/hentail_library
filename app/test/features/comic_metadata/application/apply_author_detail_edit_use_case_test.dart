import 'dart:async';

import 'package:hentai_library/features/comic_metadata/application/apply_author_detail_edit_use_case.dart';
import 'package:hentai_library/features/comic_metadata/domain/author.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail_edit_form.dart';
import 'package:test/test.dart';

import '../../../support/fakes/author_repository_test_fakes.dart';

const _original = AuthorDetail(
  id: 5,
  name: 'Alice',
  verified: false,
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

void main() {
  late _Repository repository;
  late ApplyAuthorDetailEditUseCase apply;

  setUp(() {
    repository = _Repository();
    apply = ApplyAuthorDetailEditUseCase(repository: repository);
  });

  test('an unchanged normalized form performs no query or write', () async {
    final result = await apply(
      original: _original,
      form: AuthorDetailEditForm.fromDetail(_original)
          .copyWith(name: ' Alice '),
    );

    expect(
      result,
      isA<AuthorDetailEditApplySucceeded>().having(
        (result) => result.persisted,
        'persisted',
        isFalse,
      ),
    );
    expect(repository.calls, isEmpty);
  });

  test('empty names are rejected before lookup or write', () async {
    final result = await apply(
      original: _original,
      form: AuthorDetailEditForm.fromDetail(_original).copyWith(name: '  '),
    );

    expect(
      result,
      isA<AuthorDetailEditApplyInvalid>().having(
        (result) => result.validation.nameEmpty,
        'nameEmpty',
        isTrue,
      ),
    );
    expect(repository.calls, isEmpty);
  });

  test(
    'invalid pending links reject the whole edit before lookup or write',
    () async {
      final result = await apply(
        original: _original,
        form: AuthorDetailEditForm.fromDetail(_original)
            .copyWith(name: 'Carol'),
        pendingUrl: 'https://www.pixiv.net/artworks/42',
      );

      expect(
        result,
        isA<AuthorDetailEditApplyInvalid>().having(
          (result) => result.validation.pendingUrlIssue,
          'urlIssue',
          AuthorLinkUrlIssue.invalidCreativeProfile,
        ),
      );
      expect(repository.calls, isEmpty);
    },
  );

  test(
    'a duplicate case-sensitive name blocks link edits as well as rename',
    () async {
      repository.authors = [Author(id: 9, name: 'Carol')];
      final result = await apply(
        original: _original,
        form: const AuthorDetailEditForm(name: ' Carol ', links: []),
        pendingUrl: 'https://x.com/carol',
      );

      expect(result, isA<AuthorDetailEditApplyDuplicateName>());
      expect(repository.calls, ['list']);
      expect(repository.edits, isEmpty);
    },
  );

  for (final Author author in [
    Author(id: 9, name: 'CAROL'),
    Author(id: 5, name: 'Carol'),
    Author(name: 'Carol'),
  ]) {
    test(
      'a lookup entry ${author.id}/${author.name} does not conflict with the edited identity',
      () async {
        repository.authors = [author];
        final result = await apply(
          original: _original,
          form: AuthorDetailEditForm.fromDetail(_original)
              .copyWith(name: 'Carol'),
        );

        expect(
          result,
          isA<AuthorDetailEditApplySucceeded>().having(
            (result) => result.persisted,
            'persisted',
            isTrue,
          ),
        );
        expect(repository.calls, ['list', 'apply']);
      },
    );
  }

  test(
    'rename and link changes use the entity diff in one transaction',
    () async {
      final result = await apply(
        original: _original,
        form: const AuthorDetailEditForm(
          name: ' Carol ',
          links: [
            (
              id: 8,
              platform: AuthorLinkPlatform.other,
              url: 'https://example.com/8',
            ),
          ],
        ),
        pendingUrl: ' https://x.com/carol ',
      );

      expect(
        result,
        isA<AuthorDetailEditApplySucceeded>().having(
          (result) => result.persisted,
          'persisted',
          isTrue,
        ),
      );
      expect(repository.calls, ['list', 'apply']);
      final edit = repository.edits.single;
      expect(edit.$1, 5);
      expect(edit.$2, 'Carol');
      expect(edit.$3, [7]);
      expect(edit.$4, [
        (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ]);
    },
  );

  test('link-only changes skip the name lookup', () async {
    await apply(
      original: _original,
      form: AuthorDetailEditForm.fromDetail(_original),
      pendingUrl: 'https://x.com/alice',
    );

    expect(repository.calls, ['apply']);
    expect(repository.edits.single.$2, isNull);
    expect(repository.edits.single.$3, isEmpty);
    expect(repository.edits.single.$4, [
      (platform: AuthorLinkPlatform.x, url: 'https://x.com/alice'),
    ]);
  });

  test('lookup failures propagate unchanged without a write', () async {
    final failure = StateError('lookup failed');
    repository.lookup = Future<List<Author>>.error(failure);
    await expectLater(
      apply(
        original: _original,
        form: AuthorDetailEditForm.fromDetail(_original)
            .copyWith(name: 'Carol'),
      ),
      throwsA(same(failure)),
    );

    expect(repository.calls, ['list']);
    expect(repository.edits, isEmpty);
  });

  test(
    'transaction failures propagate without retry or separate link writes',
    () async {
      final failure = StateError('transaction failed');
      repository.writeError = failure;
      await expectLater(
        apply(
          original: _original,
          form: const AuthorDetailEditForm(name: 'Carol', links: []),
        ),
        throwsA(same(failure)),
      );

      expect(repository.calls, ['list', 'apply']);
      expect(repository.edits, hasLength(1));
    },
  );

  test(
    'accepted edits retain their snapshot while name lookup is pending',
    () async {
      final gate = Completer<List<Author>>();
      repository.lookup = gate.future;
      final links = <AuthorEditLinkDraft>[
        (id: null, platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ];
      final run = apply(
        original: _original,
        form: AuthorDetailEditForm(name: 'Carol', links: links),
      );
      links.clear();
      gate.complete([]);
      await run;

      expect(repository.edits.single.$4, [
        (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ]);
    },
  );
}

class _Repository extends EmptyAuthorRepository {
  List<Author> authors = [];
  Future<List<Author>>? lookup;
  Object? writeError;
  final List<String> calls = [];
  final List<
    (int, String?, List<int>, List<({AuthorLinkPlatform platform, String url})>)
  >
  edits = [];

  @override
  Future<List<Author>> listAll() {
    calls.add('list');
    return lookup ?? Future<List<Author>>.value(authors);
  }

  @override
  Future<void> applyDetailEdit({
    required int authorId,
    String? newName,
    required List<int> deleteLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> newLinks,
  }) async {
    calls.add('apply');
    edits.add((authorId, newName, deleteLinkIds, newLinks));
    if (writeError case final Object failure) throw failure;
  }
}
