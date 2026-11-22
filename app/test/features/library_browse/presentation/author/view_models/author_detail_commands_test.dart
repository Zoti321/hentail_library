import 'dart:async';
import 'dart:typed_data';

import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

import '../../../../../support/fakes/author_repository_test_fakes.dart';

class _PendingAuthorRepository extends EmptyAuthorRepository {
  final Completer<void> completion = Completer<void>();
  bool hangRename = false;
  final List<(int, String)> renames = [];
  final List<(int, AuthorImageSlot, int)> sets = [];
  final List<(int, AuthorImageSlot)> clears = [];
  final List<(int, int)> deletedLinkIds = [];
  final List<(AuthorLinkPlatform, String)> addedLinks = [];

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
  Future<void> deleteLink({required int authorId, required int linkId}) async {
    deletedLinkIds.add((authorId, linkId));
  }

  @override
  Future<AuthorLink> addLink({
    required int authorId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {
    addedLinks.add((platform, url));
    return (id: 99, platform: platform, url: url, sortKey: 0);
  }
}

void main() {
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

  test('saveEdit renames, deletes, adds, then refreshes detail once', () async {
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

    await container.read(authorDetailCommandsProvider).saveEdit(
      authorId: 5,
      currentName: 'Alice',
      newName: 'Carol',
      originalLinkIds: const [7, 8],
      keptLinkIds: const [8],
      addedLinks: const [
        (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ],
    );
    await container.pump();
    await container.read(detail.future);

    expect(repo.renames, [(5, 'Carol')]);
    expect(repo.deletedLinkIds, [(5, 7)]);
    expect(repo.addedLinks, [
      (AuthorLinkPlatform.x, 'https://x.com/carol'),
    ]);
    expect(detailReads, 2);
  });

  test('setImage and clearImage go through repository and refresh detail', () async {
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
  });
}
