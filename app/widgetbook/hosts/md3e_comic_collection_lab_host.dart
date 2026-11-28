import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_collection_repository.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/collections_virtual_shelf_page.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/library_collections_page.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:riverpod/misc.dart' show Override;

enum ComicCollectionLabScenario { empty, populated }

class ComicCollectionVirtualShelfLabHost extends StatelessWidget {
  const ComicCollectionVirtualShelfLabHost({
    super.key,
    this.scenario = ComicCollectionLabScenario.populated,
  });

  final ComicCollectionLabScenario scenario;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: _overrides(scenario),
      child: const CollectionsVirtualShelfPage(),
    );
  }
}

class LibraryCollectionsPageLabHost extends StatelessWidget {
  const LibraryCollectionsPageLabHost({
    super.key,
    this.scenario = ComicCollectionLabScenario.populated,
  });

  final ComicCollectionLabScenario scenario;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: _overrides(scenario),
      child: const LibraryCollectionsPage(libraryId: 'lab-lib'),
    );
  }
}

List<Override> _overrides(ComicCollectionLabScenario scenario) {
  final Map<String, List<ComicUserCollection>> seed =
      scenario == ComicCollectionLabScenario.empty
      ? <String, List<ComicUserCollection>>{}
      : <String, List<ComicUserCollection>>{
          'lab-lib': <ComicUserCollection>[
            const ComicUserCollection(
              collectionId: 'c1',
              libraryId: 'lab-lib',
              name: 'Weekend reads',
              memberComicIds: <String>['comic-1', 'comic-2'],
            ),
          ],
        };
  return <Override>[
    ...domainEventBusOverrides(),
    librariesStateProvider.overrideWithValue(
      const AsyncData<LibrariesState>(
        LibrariesState(
          libraries: <LocalLibrary>[
            (
              libraryId: 'lab-lib',
              kind: 'local',
              catalogKind: 'comic',
              rootPath: '/comics',
              name: 'Lab library',
              enabledResourceFormatCategories: [],
              username: '',
              allowHttp: false,
              scanOnStartup: false,
              scanInterval: ScanInterval.disabled,
              pinned: false,
              sidebarOrder: 0,
            ),
          ],
        ),
      ),
    ),
    comicCollectionRepositoryProvider.overrideWithValue(
      _LabComicCollectionRepository(seed: seed),
    ),
  ];
}

class _LabComicCollectionRepository implements ComicCollectionRepository {
  _LabComicCollectionRepository({required Map<String, List<ComicUserCollection>> seed})
    : _byLibrary = seed;

  final Map<String, List<ComicUserCollection>> _byLibrary;

  @override
  Future<void> addMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) async {}

  @override
  Future<ComicUserCollection> create({
    required String libraryId,
    required String name,
  }) async => ComicUserCollection(
    collectionId: 'new',
    libraryId: libraryId,
    name: name,
    memberComicIds: const <String>[],
  );

  @override
  Future<void> delete({
    required String libraryId,
    required String collectionId,
  }) async {}

  @override
  Future<ComicUserCollection> get({
    required String libraryId,
    required String collectionId,
  }) async => _byLibrary[libraryId]!.first;

  @override
  Future<List<ComicUserCollection>> listForLibrary(String libraryId) async =>
      List<ComicUserCollection>.from(
        _byLibrary[libraryId] ?? const <ComicUserCollection>[],
      );

  @override
  Future<void> removeMembers({
    required String libraryId,
    required String collectionId,
    required List<String> comicIds,
  }) async {}

  @override
  Future<void> rename({
    required String libraryId,
    required String collectionId,
    required String name,
  }) async {}

  @override
  Future<void> reorderMembers({
    required String libraryId,
    required String collectionId,
    required List<String> orderedIds,
  }) async {}
}