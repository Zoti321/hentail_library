import 'dart:async';
import 'dart:typed_data';

import 'package:hentai_library/features/comic_metadata/public/author_detail_edit.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

import '../../../../../support/fakes/author_repository_test_fakes.dart';

class _PendingAuthorRepository extends EmptyAuthorRepository {
  final Completer<void> completion = Completer<void>();
  bool hangRename = false;
  bool hangApplyEdit = false;
  Object? applyEditError;
  Future<List<Author>>? lookup;
  final List<(int, String)> renames = [];
  final List<(int, AuthorImageSlot, int)> sets = [];
  final List<(int, AuthorImageSlot)> clears = [];
  final List<
    (int, String?, List<int>, List<({AuthorLinkPlatform platform, String url})>)
  >
  applyEdits = [];

  @override
  Future<List<Author>> listAll() => lookup ?? super.listAll();

  @override
  Future<void> renameById(int authorId, String newName) {
    renames.add((authorId, newName));
    if (hangRename) {
      return completion.future;
    }
    return Future<void>.value();
  }

  @override
  Future<void> rename(String oldName, String newName) =>
      throw StateError('Name-based rename is not an identity command');

  @override
  Future<void> setImage({
    required int authorId,
    required AuthorImageSlot slot,
    required Uint8List bytes,
  }) async {
    sets.add((authorId, slot, bytes.length));
  }

  @override
  Future<void> clearImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async {
    clears.add((authorId, slot));
  }

  @override
  Future<void> applyDetailEdit({
    required int authorId,
    String? newName,
    required List<int> deleteLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> newLinks,
  }) {
    applyEdits.add((authorId, newName, deleteLinkIds, newLinks));
    if (applyEditError != null) {
      return Future<void>.error(applyEditError!);
    }
    if (hangApplyEdit) {
      return completion.future;
    }
    return Future<void>.value();
  }
}

AuthorDetail _authorDetailStub({
  required int id,
  required String name,
  required List<int> linkIds,
}) {
  return AuthorDetail(
    id: id,
    name: name,
    verified: false,
    links: <AuthorLink>[
      for (final int linkId in linkIds)
        (
          id: linkId,
          platform: AuthorLinkPlatform.other,
          url: 'https://example.com/$linkId',
          sortKey: linkId,
        ),
    ],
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
  for (final bool duringLookup in [false, true]) {
    for (final bool fail in [false, true]) {
      test(
        'saveEdit retains its result after disposal during ${duringLookup ? 'lookup' : 'transaction'}; failure=$fail',
        () async {
          final repo = _PendingAuthorRepository()
            ..hangApplyEdit = !duringLookup;
          final lookup = Completer<List<Author>>();
          if (duringLookup) repo.lookup = lookup.future;
          final container = ProviderContainer(
            overrides: [authorRepoProvider.overrideWithValue(repo)],
          );
          final detail = _authorDetailStub(id: 5, name: 'Alice', linkIds: []);
          final failure = StateError('owner operation failed');
          final pending = container
              .read(authorDetailCommandsProvider)
              .saveEdit(
                detail: detail,
                form: AuthorDetailEditForm.fromDetail(detail)
                    .copyWith(name: 'Carol'),
              );
          final observed = expectLater(
            pending,
            fail
                ? throwsA(same(failure))
                : completion(isA<AuthorDetailEditApplySucceeded>()),
          );
          if (!duringLookup) await container.pump();
          container.dispose();

          if (duringLookup) {
            if (fail) {
              lookup.completeError(failure);
            } else {
              lookup.complete([]);
            }
          } else if (fail) {
            repo.completion.completeError(failure);
          } else {
            repo.completion.complete();
          }
          await observed;
          expect(repo.applyEdits, hasLength(duringLookup && fail ? 0 : 1));
        },
      );
    }
  }

  test('invalid and unchanged edits do not invalidate detail', () async {
    final repo = _PendingAuthorRepository();
    var detailReads = 0;
    final provider = authorDetailProvider(5);
    final container = ProviderContainer(
      overrides: [
        authorRepoProvider.overrideWithValue(repo),
        provider.overrideWith((_) async {
          detailReads++;
          return null;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    final detail = _authorDetailStub(id: 5, name: 'Alice', linkIds: []);
    final commands = container.read(authorDetailCommandsProvider);

    expect(
      await commands.saveEdit(
        detail: detail,
        form: const AuthorDetailEditForm(name: '', links: []),
      ),
      isA<AuthorDetailEditApplyInvalid>(),
    );
    expect(
      await commands.saveEdit(
        detail: detail,
        form: AuthorDetailEditForm.fromDetail(detail),
      ),
      isA<AuthorDetailEditApplySucceeded>().having(
        (result) => result.persisted,
        'persisted',
        isFalse,
      ),
    );
    repo.lookup = Future.value([Author(id: 9, name: 'Carol')]);
    expect(
      await commands.saveEdit(
        detail: detail,
        form: AuthorDetailEditForm.fromDetail(detail).copyWith(name: 'Carol'),
      ),
      isA<AuthorDetailEditApplyDuplicateName>(),
    );
    await container.pump();

    expect(detailReads, 1);
    expect(repo.applyEdits, isEmpty);
  });

  for (final String operation in [
    'add link',
    'update link',
    'delete link',
    'set image',
    'clear image',
  ]) {
    test('$operation survives disposal after acceptance', () async {
      final repo = _PendingAuthorRepository();
      final container = ProviderContainer(
        overrides: [authorRepoProvider.overrideWithValue(repo)],
      );
      final commands = container.read(authorDetailCommandsProvider);
      final Future<void> pending = switch (operation) {
        'add link' => commands.addLink(
          authorId: 5,
          platform: AuthorLinkPlatform.x,
          url: 'https://x.com/alice',
        ),
        'update link' => commands.updateLink(
          authorId: 5,
          linkId: 7,
          platform: AuthorLinkPlatform.x,
          url: 'https://x.com/alice',
        ),
        'delete link' => commands.deleteLink(authorId: 5, linkId: 7),
        'set image' => commands.setImage(
          authorId: 5,
          slot: AuthorImageSlot.avatar,
          bytes: Uint8List.fromList([1]),
        ),
        _ => commands.clearImage(authorId: 5, slot: AuthorImageSlot.avatar),
      };
      container.dispose();

      await expectLater(pending, completes);
    });
  }

  test(
    'rename passes identity and refreshes only its detail after success',
    () async {
      final repo = _PendingAuthorRepository()..hangRename = true;
      var detailReads = 0;
      var otherReads = 0;
      final detail = authorDetailProvider(42);
      final other = authorDetailProvider(7);
      final container = ProviderContainer(
        overrides: [
          authorRepoProvider.overrideWithValue(repo),
          detail.overrideWith((_) async {
            detailReads++;
            return null;
          }),
          other.overrideWith((_) async {
            otherReads++;
            return null;
          }),
        ],
      );
      addTearDown(container.dispose);
      container.listen(detail, (_, _) {});
      container.listen(other, (_, _) {});
      await container.read(detail.future);
      await container.read(other.future);

      final pending = container
          .read(authorDetailCommandsProvider)
          .rename(authorId: 42, newName: 'Bob');
      await container.pump();
      expect(repo.renames, [(42, 'Bob')]);
      expect(detailReads, 1);
      expect(otherReads, 1);

      repo.completion.complete();
      await pending;
      await container.pump();
      await container.read(detail.future);
      expect(detailReads, 2);
      expect(otherReads, 1);
    },
  );

  test(
    'rename failure propagates unchanged without invalidating detail',
    () async {
      final repo = _PendingAuthorRepository()..hangRename = true;
      var detailReads = 0;
      final detail = authorDetailProvider(42);
      final container = ProviderContainer(
        overrides: [
          authorRepoProvider.overrideWithValue(repo),
          detail.overrideWith((_) async {
            detailReads++;
            return null;
          }),
        ],
      );
      addTearDown(container.dispose);
      container.listen(detail, (_, _) {});
      await container.read(detail.future);
      final failure = StateError('name already exists');

      final pending = container
          .read(authorDetailCommandsProvider)
          .rename(authorId: 42, newName: 'Bob');
      final expectation = expectLater(pending, throwsA(same(failure)));
      repo.completion.completeError(failure);
      await expectation;
      await container.pump();

      expect(repo.renames, [(42, 'Bob')]);
      expect(detailReads, 1);
    },
  );

  test(
    'disposing during rename does not turn a committed write into failure',
    () async {
      final repo = _PendingAuthorRepository()..hangRename = true;
      final container = ProviderContainer(
        overrides: [authorRepoProvider.overrideWithValue(repo)],
      );
      final pending = container
          .read(authorDetailCommandsProvider)
          .rename(authorId: 42, newName: 'Bob');
      container.dispose();

      repo.completion.complete();
      await pending;

      expect(repo.renames, [(42, 'Bob')]);
    },
  );

  test('saveEdit applies one detail edit then refreshes detail once', () async {
    final repo = _PendingAuthorRepository();
    var detailReads = 0;
    final detail = authorDetailProvider(5);
    final container = ProviderContainer(
      overrides: [
        authorRepoProvider.overrideWithValue(repo),
        detail.overrideWith((_) async {
          detailReads++;
          return null;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(detail, (_, _) {});
    await container.read(detail.future);

    await container
        .read(authorDetailCommandsProvider)
        .saveEdit(
          detail: _authorDetailStub(
            id: 5,
            name: 'Alice',
            linkIds: const <int>[7, 8],
          ),
          form: const AuthorDetailEditForm(
            name: 'Carol',
            links: <AuthorEditLinkDraft>[
              (
                id: 8,
                platform: AuthorLinkPlatform.other,
                url: 'https://example.com/8',
              ),
              (
                id: null,
                platform: AuthorLinkPlatform.x,
                url: 'https://x.com/carol',
              ),
            ],
          ),
        );
    await container.pump();
    await container.read(detail.future);

    expect(repo.applyEdits, hasLength(1));
    expect(repo.applyEdits.single.$1, 5);
    expect(repo.applyEdits.single.$2, 'Carol');
    expect(repo.applyEdits.single.$3, [7]);
    expect(repo.applyEdits.single.$4, [
      (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
    ]);
    expect(detailReads, 2);
  });

  test('saveEdit failure does not invalidate detail', () async {
    final repo = _PendingAuthorRepository()
      ..applyEditError = StateError('partial write');
    var detailReads = 0;
    final detail = authorDetailProvider(5);
    final container = ProviderContainer(
      overrides: [
        authorRepoProvider.overrideWithValue(repo),
        detail.overrideWith((_) async {
          detailReads++;
          return null;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(detail, (_, _) {});
    await container.read(detail.future);

    await expectLater(
      container
          .read(authorDetailCommandsProvider)
          .saveEdit(
            detail: _authorDetailStub(
              id: 5,
              name: 'Alice',
              linkIds: const <int>[7],
            ),
            form: const AuthorDetailEditForm(
              name: 'Carol',
              links: <AuthorEditLinkDraft>[],
            ),
          ),
      throwsA(isA<StateError>()),
    );
    await container.pump();
    expect(repo.applyEdits, hasLength(1));
    expect(detailReads, 1);
  });

  test(
    'setImage and clearImage go through repository and refresh detail',
    () async {
      final repo = _PendingAuthorRepository();
      var detailReads = 0;
      final detail = authorDetailProvider(9);
      final container = ProviderContainer(
        overrides: [
          authorRepoProvider.overrideWithValue(repo),
          detail.overrideWith((_) async {
            detailReads++;
            return null;
          }),
        ],
      );
      addTearDown(container.dispose);
      container.listen(detail, (_, _) {});
      await container.read(detail.future);

      await container
          .read(authorDetailCommandsProvider)
          .setImage(
            authorId: 9,
            slot: AuthorImageSlot.avatar,
            bytes: Uint8List.fromList(<int>[1, 2, 3]),
          );
      await container.pump();
      await container.read(detail.future);
      expect(repo.sets, [(9, AuthorImageSlot.avatar, 3)]);
      expect(detailReads, 2);

      await container
          .read(authorDetailCommandsProvider)
          .clearImage(authorId: 9, slot: AuthorImageSlot.avatar);
      await container.pump();
      await container.read(detail.future);
      expect(repo.clears, [(9, AuthorImageSlot.avatar)]);
      expect(detailReads, 3);
    },
  );
}
