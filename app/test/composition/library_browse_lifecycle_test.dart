import 'package:hentai_library/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:hentai_library/features/library_admin/domain/library_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/feature_state_overrides.dart';
import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/composition/platform_overrides.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes/author_repository_test_fakes.dart';

LocalLibrary _library(String id, String catalogKind) => (
  libraryId: id,
  kind: 'local',
  catalogKind: catalogKind,
  rootPath: '/$id',
  name: id,
  enabledResourceFormatCategories: [],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);

class _Libraries implements LibraryRepository {
  final libraries = [
    _library('a', 'comic'),
    _library('b', 'comic'),
    _library('i', 'image_set'),
  ];
  @override
  Future<List<LocalLibrary>> list() async => List.of(libraries);
  @override
  Future<void> delete(String libraryId) async {
    if (libraryId == 'b') throw StateError('delete failed');
    libraries.removeWhere((library) => library.libraryId == libraryId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnavailableComicPreferences
    extends LibraryBrowsePreferencesRepositoryImpl {
  const _UnavailableComicPreferences()
    : super(authors: const EmptyAuthorRepository());

  @override
  Future<void> clearLibrary(String libraryId) async =>
      throw StateError('storage unavailable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('library list seeds unopened catalogs and only successful deletion clears their preferences', () async {
    SharedPreferences.setMockInitialValues({
      'library_page_size_comics': 100,
      'library_needs_metadata_only': true,
      'image_set_browse_page_size': 200,
    });
    final libraries = _Libraries();
    final container = ProviderContainer(
      overrides: [
        ...platformOverrides(),
        ...featureStateOverrides(),
        ...domainEventBusOverrides(),
        ...libraryBrowsePreferencesOverrides(),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
        libraryRepoProvider.overrideWithValue(libraries),
      ],
    );
    addTearDown(container.dispose);
    await container.read(librariesProvider.future);
    final comics = container.read(libraryBrowsePreferencesRepositoryProvider);
    final images = container.read(imageSetBrowsePreferencesRepositoryProvider);
    expect((await comics.loadPageSizes('a')).comics, 100);
    expect((await comics.loadPageSizes('b')).comics, 100);
    expect((await images.load('i')).pageSize, 200);
    expect((await images.load('a')).pageSize, kDefaultPageSize);
    expect((await comics.loadPageSizes('i')).comics, kDefaultPageSize);
    libraries.libraries.add(_library('new', 'comic'));
    await container.read(librariesProvider.notifier).refresh();
    expect((await comics.loadPageSizes('new')).comics, kDefaultPageSize);
    final delete = container.read(deleteLibraryCommandProvider);
    expect(
      (await container.read(libraryComicFiltersProvider('a').future))
          .needsMetadataOnly,
      isTrue,
    );
    await delete('a');
    expect((await comics.loadPageSizes('a')).comics, kDefaultPageSize);
    expect(
      (await container.read(libraryComicFiltersProvider('a').future))
          .needsMetadataOnly,
      isFalse,
    );
    await expectLater(delete('b'), throwsStateError);
    expect((await comics.loadPageSizes('b')).comics, 100);
    await delete('i');
    expect((await images.load('i')).pageSize, kDefaultPageSize);
  });
  test(
    'failed preference cleanup still drops session filters after deletion',
    () async {
      SharedPreferences.setMockInitialValues({});
      final libraries = _Libraries();
      final container = ProviderContainer(
        overrides: [
          ...platformOverrides(),
          ...featureStateOverrides(),
          ...domainEventBusOverrides(),
          libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
            const _UnavailableComicPreferences(),
          ),
          libraryRepoProvider.overrideWithValue(libraries),
        ],
      );
      addTearDown(container.dispose);
      await container.read(librariesProvider.future);
      final filters = libraryComicFiltersProvider('a');
      await container
          .read(filters.notifier)
          .toggleIncludeSet(LibraryIncludeSetKind.language, 'ja');
      expect(
        (await container.read(filters.future)).languageFilter,
        contains('ja'),
      );
      await container.read(deleteLibraryCommandProvider)('a');
      expect(libraries.libraries.map((l) => l.libraryId), isNot(contains('a')));
      expect((await container.read(filters.future)).languageFilter, isEmpty);
    },
  );
}
