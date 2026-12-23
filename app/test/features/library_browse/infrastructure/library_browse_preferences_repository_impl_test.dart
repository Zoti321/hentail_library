import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic/public/contracts.dart';
import 'package:hentai_library/features/series/public/contracts.dart';
import 'package:hentai_library/features/comic_metadata/public/contracts.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_metadata_filter_selection.dart';
import 'package:hentai_library/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/fakes/author_repository_test_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LibraryBrowsePreferencesRepository repository;

  setUp(() {
    SharedPreferences.setMockInitialValues({'unrelated_setting': true});
    repository = const LibraryBrowsePreferencesRepositoryImpl(
      authors: EmptyAuthorRepository(),
    );
  });

  test(
    'round-trips persistent comic dimensions and clears only comic keys',
    () async {
      await repository.saveComicAgeRestriction(
        'a',
        LibraryAgeRestrictionFilter.r18Only,
      );
      await repository.saveComicMediaTypes(
        'a',
        const LibraryMediaTypeFilterSelection({
          LibraryMediaTypeFilterOption.pdf,
        }),
      );
      final tags = const LibraryMetadataFilterSelection().withToggled('tag');
      final authors = const LibraryMetadataFilterSelection().withToggled('7');
      await repository.saveComicTags('a', tags);
      await repository.saveComicAuthors('a', authors);
      await repository.saveNeedsMetadataOnly('a', true);
      await repository.saveComicGrouping('a', LibraryComicGrouping.none);
      await repository.saveComicSort(
        'a',
        LibraryComicSortOption(
          field: LibraryComicSortField.readAt,
          descending: true,
        ),
      );
      await repository.saveSeriesAgeRestriction(
        'a',
        LibraryAgeRestrictionFilter.allAges,
      );

      final loaded = await repository.loadComicFilters('a');
      expect(loaded.ageRestriction, LibraryAgeRestrictionFilter.r18Only);
      expect(loaded.mediaTypeFilter.selected, {
        LibraryMediaTypeFilterOption.pdf,
      });
      expect(loaded.tagFilter, tags);
      expect(loaded.authorFilter, authors);
      expect(loaded.needsMetadataOnly, isTrue);
      expect(loaded.grouping, LibraryComicGrouping.none);
      expect(loaded.sortOption.field, LibraryComicSortField.readAt);
      expect(loaded.sortOption.descending, isTrue);
      expect(loaded.languageFilter, isEmpty);
      expect(loaded.parodyFilter.isActive, isFalse);
      expect(loaded.characterFilter.isActive, isFalse);

      expect(
        await repository.loadComicFilters('b'),
        LibraryComicBrowsePreferences.defaults,
      );
      await repository.saveComicTags('b', tags);
      await repository.resetComicFilters('a');
      expect((await repository.loadComicFilters('b')).tagFilter, tags);
      expect(
        await repository.loadComicFilters('a'),
        LibraryComicBrowsePreferences.defaults,
      );
      expect(
        (await repository.loadSeriesFilters('a')).ageRestriction,
        LibraryAgeRestrictionFilter.allAges,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('unrelated_setting'), isTrue);
      expect(
        prefs.containsKey(kLibrarySeriesAgeRestrictionStorageKey),
        isFalse,
      );
    },
  );

  test('round-trips series dimensions without touching comics', () async {
    await repository.saveSeriesAgeRestriction(
      'a',
      LibraryAgeRestrictionFilter.r18Only,
    );
    await repository.saveSeriesSerializationStatus(
      'a',
      LibrarySerializationStatusFilter.ongoing,
    );
    await repository.saveSeriesGrouping(
      'a',
      LibrarySeriesGrouping.bySerializationStatus,
    );
    await repository.saveSeriesSort(
      'a',
      LibrarySeriesSortOption(
        field: LibrarySeriesSortField.comicCount,
        descending: true,
      ),
    );
    final loaded = await repository.loadSeriesFilters('a');
    expect(loaded.ageRestriction, LibraryAgeRestrictionFilter.r18Only);
    expect(
      loaded.serializationStatusFilter,
      LibrarySerializationStatusFilter.ongoing,
    );
    expect(loaded.grouping, LibrarySeriesGrouping.bySerializationStatus);
    expect(loaded.sortOption.field, LibrarySeriesSortField.comicCount);
    expect(loaded.sortOption.descending, isTrue);
    expect(
      await repository.loadSeriesFilters('b'),
      LibrarySeriesBrowsePreferences.defaults,
    );
    await repository.resetSeriesFilters('a');
    expect(
      await repository.loadSeriesFilters('a'),
      LibrarySeriesBrowsePreferences.defaults,
    );
    expect((await SharedPreferences.getInstance()).getKeys(), {
      'unrelated_setting',
    });
  });

  test(
    'legacy author names migrate once and current IDs survive missing authors',
    () async {
      SharedPreferences.setMockInitialValues({
        'library_author_filter_include': ['known', 'missing'],
        'library_author_filter_exclude': ['excluded'],
      });
      final withAuthors = LibraryBrowsePreferencesRepositoryImpl(
        authors: _Authors(),
      );
      await withAuthors.migrateLegacy(['a', 'b']);
      final migrated = await withAuthors.loadComicFilters('a');
      expect(migrated.authorFilter.includeNames(), ['7']);
      expect(migrated.authorFilter.excludeNames(), ['8']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('library_author_filter_include'), isFalse);
      expect(prefs.containsKey('library_author_filter_exclude'), isFalse);
      expect(
        (await repository.loadComicFilters('b')).authorFilter,
        migrated.authorFilter,
      );
    },
  );

  test(
    'seeds unopened Libraries, preserves scoped values and retires global keys',
    () async {
      final legacy = {
        kLegacyLibraryAgeRestrictionStorageKey: 'r18Only',
        LibraryComicGrouping.legacyExpandBySeriesStorageKey: false,
        'library_tag_filter_include': ['action'],
        'library_needs_metadata_only': true,
        'library_sort_series': 'comicCount,true',
        'library_page_size_comics': 100,
        'library_page_size_series': 20,
      };
      SharedPreferences.setMockInitialValues(legacy);
      await repository.savePageSize('a', LibraryDisplayTarget.comics, 200);
      await repository.migrateLegacy(['a', 'unopened']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().intersection(legacy.keys.toSet()), isEmpty);
      await repository.resetComicFilters('a');
      await repository.migrateLegacy(['a', 'unopened', 'new']);
      expect(
        await repository.loadComicFilters('a'),
        LibraryComicBrowsePreferences.defaults,
      );
      expect(await repository.loadPageSizes('a'), (comics: 200, series: 20));
      final comics = await repository.loadComicFilters('unopened');
      expect(comics.ageRestriction, LibraryAgeRestrictionFilter.r18Only);
      expect(comics.grouping, LibraryComicGrouping.none);
      expect(comics.tagFilter.includeNames(), {'action'});
      expect(comics.needsMetadataOnly, isTrue);
      final series = await repository.loadSeriesFilters('unopened');
      expect(series.ageRestriction, LibraryAgeRestrictionFilter.r18Only);
      expect(series.sortOption.field, LibrarySeriesSortField.comicCount);
      expect(series.sortOption.descending, isTrue);
      expect(await repository.loadPageSizes('unopened'), (
        comics: 100,
        series: 20,
      ));
      await prefs.setBool('library_needs_metadata_only', true);
      await repository.migrateLegacy(['a', 'unopened', 'new']);
      expect(
        await repository.loadComicFilters('a'),
        LibraryComicBrowsePreferences.defaults,
      );
      expect(
        await repository.loadComicFilters('new'),
        LibraryComicBrowsePreferences.defaults,
      );
      expect(
        await repository.loadSeriesFilters('new'),
        LibrarySeriesBrowsePreferences.defaults,
      );
      expect(await repository.loadPageSizes('new'), (
        comics: kDefaultPageSize,
        series: kDefaultPageSize,
      ));
    },
  );

  test('an obsolete age filter cannot reappear after migration', () async {
    SharedPreferences.setMockInitialValues({
      kLegacyLibraryAgeRestrictionStorageKey: 'r18Only',
      kLibraryComicsAgeRestrictionStorageKey: 'allAges',
    });
    await repository.migrateLegacy(['a']);
    await repository.migrateLegacy(['a', 'new']);
    expect(
      (await repository.loadComicFilters('a')).ageRestriction,
      LibraryAgeRestrictionFilter.allAges,
    );
    expect(
      await repository.loadSeriesFilters('a'),
      LibrarySeriesBrowsePreferences.defaults,
    );
    expect(
      await repository.loadComicFilters('new'),
      LibraryComicBrowsePreferences.defaults,
    );
  });

  test(
    'clears both tabs and page sizes only for the deleted Library',
    () async {
      await repository.savePreferLibraryRootSeries(false);
      await repository.saveDefaultLibraryDisplayTarget(
        LibraryDisplayTarget.series,
      );
      await repository.savePageSize('other', LibraryDisplayTarget.series, 100);
      final prefs = await SharedPreferences.getInstance();
      final retained = prefs.getKeys();
      await repository.savePageSize('a', LibraryDisplayTarget.comics, 200);
      await repository.savePageSize('a', LibraryDisplayTarget.series, 20);
      await repository.saveNeedsMetadataOnly('a', true);
      await repository.saveSeriesAgeRestriction(
        'a',
        LibraryAgeRestrictionFilter.r18Only,
      );
      await repository.clearLibrary('a');
      expect(prefs.getKeys(), retained);
      expect((await repository.loadPageSizes('other')).series, 100);
      final shell = await repository.loadShellPreferences();
      expect(shell.preferLibraryRootSeries, isFalse);
      expect(shell.defaultLibraryDisplayTarget, LibraryDisplayTarget.series);
    },
  );

  test('page sizes normalize legacy and invalid values and default removes only its key', () async {
    SharedPreferences.setMockInitialValues({
      'library_page_size_comics': 500,
      'library_page_size_series': -1,
      'unrelated_setting': true,
    });
    await repository.migrateLegacy(['a']);
    expect(await repository.loadPageSizes('a'), (
      comics: 200,
      series: kDefaultPageSize,
    ));
    await repository.savePageSize('a', LibraryDisplayTarget.series, 100);
    await repository.savePageSize(
      'a',
      LibraryDisplayTarget.comics,
      kDefaultPageSize,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('library_page_size_comics'), isFalse);
    expect(await repository.loadPageSizes('a'), (
      comics: kDefaultPageSize,
      series: 100,
    ));
    expect(prefs.getBool('unrelated_setting'), isTrue);
  });
}

class _Authors extends EmptyAuthorRepository {
  @override
  Future<List<Author>> listAll() async => [
    Author(id: 7, name: 'known'),
    Author(id: 8, name: 'excluded'),
  ];
}
