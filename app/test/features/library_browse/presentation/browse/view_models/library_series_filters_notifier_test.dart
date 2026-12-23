import 'package:hentai_library/infrastructure/preferences/library_scoped_preferences.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';

import '../../../../../support/fakes/author_repository_test_fakes.dart';

import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/features/series/domain/library_series_grouping.dart';
import 'package:hentai_library/features/series/domain/library_series_filter.dart';
import 'package:hentai_library/features/series/domain/library_series_sort_option.dart';
import 'package:hentai_library/features/series/domain/library_serialization_status_filter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_library_browse_shell_preferences_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<SharedPreferences> mockPrefs() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    return SharedPreferences.getInstance();
  }

  Future<LibrarySeriesBrowsePreferences> readState(
    ProviderContainer container,
  ) {
    return container.read(librarySeriesFiltersProvider('a').future);
  }

  test('未落盘时维度全部取默认值', () async {
    await mockPrefs();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...libraryBrowsePreferencesOverrides(),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.read(browseLibraryIdProvider.notifier).setId('a');

    final LibrarySeriesBrowsePreferences state = await readState(container);

    expect(state, LibrarySeriesBrowsePreferences.defaults);
    expect(state.ageRestriction, LibraryAgeRestrictionFilter.unrestricted);
    expect(
      state.serializationStatusFilter,
      LibrarySerializationStatusFilter.unrestricted,
    );
    expect(state.grouping, LibrarySeriesGrouping.defaultValue);
    expect(state.sortOption, kLibraryDefaultSeriesSortOption);
  });

  test('筛选与分组维度写回自己的键', () async {
    final prefs = LibraryScopedPreferences(await mockPrefs(), 'a');
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...libraryBrowsePreferencesOverrides(),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.read(browseLibraryIdProvider.notifier).setId('a');
    await readState(container);

    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setAgeRestriction(LibraryAgeRestrictionFilter.r18Only);
    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setSerializationStatusFilter(LibrarySerializationStatusFilter.ongoing);
    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setGrouping(LibrarySeriesGrouping.bySerializationStatus);
    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setSortField(LibrarySeriesSortField.comicCount);

    expect(
      prefs.getString(kLibrarySeriesAgeRestrictionStorageKey),
      LibraryAgeRestrictionFilter.r18Only.name,
    );
    expect(
      prefs.getString(LibrarySerializationStatusFilter.storageKey),
      LibrarySerializationStatusFilter.ongoing.name,
    );
    expect(
      prefs.getString(LibrarySeriesGrouping.storageKey),
      LibrarySeriesGrouping.bySerializationStatus.name,
    );
    expect(prefs.getString('library_sort_series'), 'comicCount,false');
  });

  test('resetAll 清空全部键并恢复默认', () async {
    final prefs = LibraryScopedPreferences(await mockPrefs(), 'a');
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...libraryBrowsePreferencesOverrides(),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.read(browseLibraryIdProvider.notifier).setId('a');
    await readState(container);

    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setAgeRestriction(LibraryAgeRestrictionFilter.r18Only);
    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setGrouping(LibrarySeriesGrouping.bySerializationStatus);
    await container
        .read(activeLibrarySeriesFiltersNotifierProvider)
        .setSortField(LibrarySeriesSortField.comicCount);

    await container.read(activeLibrarySeriesFiltersNotifierProvider).resetAll();

    expect(await readState(container), LibrarySeriesBrowsePreferences.defaults);
    expect(prefs.containsKey(kLibrarySeriesAgeRestrictionStorageKey), false);
    expect(prefs.containsKey(LibrarySeriesGrouping.storageKey), false);
    expect(prefs.containsKey('library_sort_series'), false);
  });

  test('查询 filter 的 prefer root 来自 browse shell prefs', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
          FakeLibraryBrowseShellPreferencesRepository(
            initial: const LibraryBrowseShellPreferences(
              preferLibraryRootSeries: false,
            ),
          ),
        ),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.read(browseLibraryIdProvider.notifier).setId('a');
    await readState(container);
    await container.read(libraryBrowseShellPreferencesProvider.future);

    final LibrarySeriesFilter filter = container.read(
      librarySeriesFiltersQueryProvider,
    );

    expect(filter.preferLibraryRootSeries, isFalse);
  });

  group('decodeLibrarySeriesSortOption', () {
    test('maps legacy title field to name', () {
      final LibrarySeriesSortOption option = decodeLibrarySeriesSortOption(
        'title,true',
      );

      expect(option.field, LibrarySeriesSortField.name);
      expect(option.descending, isTrue);
    });
  });
}
