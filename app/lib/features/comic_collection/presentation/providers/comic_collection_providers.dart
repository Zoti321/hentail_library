import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_collection_repository.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_collection_virtual_shelf.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_revisions.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

final Provider<ComicCollectionRepository> comicCollectionRepositoryProvider =
    requiredProvider('comicCollectionRepositoryProvider');

final comicCollectionsForLibraryProvider = FutureProvider.autoDispose
    .family<List<ComicUserCollection>, String>((Ref ref, String libraryId) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      return ref.watch(comicCollectionRepositoryProvider).listForLibrary(
        libraryId,
      );
    });

final comicCollectionsVirtualShelfProvider =
    FutureProvider.autoDispose<List<ComicCollectionVirtualShelfEntry>>((
      Ref ref,
    ) async {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      final LibrariesState? libraries =
          ref.watch(librariesStateProvider).asData?.value;
      if (libraries == null) {
        return const <ComicCollectionVirtualShelfEntry>[];
      }
      final ComicCollectionRepository repo = ref.watch(
        comicCollectionRepositoryProvider,
      );
      final List<({String libraryId, String libraryName})> comicLibraries =
          <({String libraryId, String libraryName})>[];
      final Map<String, List<ComicUserCollection>> byLibrary =
          <String, List<ComicUserCollection>>{};
      for (final LocalLibrary library in libraries.libraries) {
        if (!isComicLibrary(library)) {
          continue;
        }
        comicLibraries.add((
          libraryId: library.libraryId,
          libraryName: localLibraryDisplayName(library),
        ));
        byLibrary[library.libraryId] = await repo.listForLibrary(
          library.libraryId,
        );
      }
      return buildComicCollectionsVirtualShelf(
        comicLibraries: comicLibraries,
        collectionsByLibraryId: byLibrary,
      );
    });

typedef ComicCollectionCreateCommand =
    Future<ComicUserCollection> Function(String libraryId, String name);
typedef ComicCollectionRenameCommand =
    Future<void> Function(String libraryId, String collectionId, String name);
typedef ComicCollectionDeleteCommand =
    Future<void> Function(String libraryId, String collectionId);
typedef ComicCollectionAddMembersCommand =
    Future<void> Function(
      String libraryId,
      String collectionId,
      List<String> comicIds,
    );
typedef ComicCollectionRemoveMembersCommand =
    Future<void> Function(
      String libraryId,
      String collectionId,
      List<String> comicIds,
    );

void _invalidateCollectionQueries(Ref ref, String libraryId) {
  ref.invalidate(comicCollectionsForLibraryProvider(libraryId));
  ref.invalidate(comicCollectionsVirtualShelfProvider);
}

final Provider<ComicCollectionCreateCommand>
comicCollectionCreateCommandProvider = Provider<ComicCollectionCreateCommand>((
  Ref ref,
) {
  return (String libraryId, String name) async {
    final ComicUserCollection created = await ref
        .read(comicCollectionRepositoryProvider)
        .create(libraryId: libraryId, name: name);
    _invalidateCollectionQueries(ref, libraryId);
    return created;
  };
});

final Provider<ComicCollectionRenameCommand>
comicCollectionRenameCommandProvider = Provider<ComicCollectionRenameCommand>((
  Ref ref,
) {
  return (String libraryId, String collectionId, String name) async {
    await ref
        .read(comicCollectionRepositoryProvider)
        .rename(
          libraryId: libraryId,
          collectionId: collectionId,
          name: name,
        );
    _invalidateCollectionQueries(ref, libraryId);
  };
});

final Provider<ComicCollectionDeleteCommand>
comicCollectionDeleteCommandProvider = Provider<ComicCollectionDeleteCommand>((
  Ref ref,
) {
  return (String libraryId, String collectionId) async {
    await ref
        .read(comicCollectionRepositoryProvider)
        .delete(libraryId: libraryId, collectionId: collectionId);
    _invalidateCollectionQueries(ref, libraryId);
  };
});

final Provider<ComicCollectionAddMembersCommand>
comicCollectionAddMembersCommandProvider =
    Provider<ComicCollectionAddMembersCommand>((Ref ref) {
      return (
        String libraryId,
        String collectionId,
        List<String> comicIds,
      ) async {
        await ref
            .read(comicCollectionRepositoryProvider)
            .addMembers(
              libraryId: libraryId,
              collectionId: collectionId,
              comicIds: comicIds,
            );
        _invalidateCollectionQueries(ref, libraryId);
      };
    });

final Provider<ComicCollectionRemoveMembersCommand>
comicCollectionRemoveMembersCommandProvider =
    Provider<ComicCollectionRemoveMembersCommand>((Ref ref) {
      return (
        String libraryId,
        String collectionId,
        List<String> comicIds,
      ) async {
        await ref
            .read(comicCollectionRepositoryProvider)
            .removeMembers(
              libraryId: libraryId,
              collectionId: collectionId,
              comicIds: comicIds,
            );
        _invalidateCollectionQueries(ref, libraryId);
      };
    });