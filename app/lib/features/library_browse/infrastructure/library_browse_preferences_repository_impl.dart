import 'package:eromi/infrastructure/preferences/library_scoped_preferences.dart';
import 'package:eromi/features/library_browse/infrastructure/preferences/library_browse_shell_preference_storage.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/domain/models/value_objects/page_request.dart';
import 'package:eromi/shared/domain/models/value_objects/library_tab_page_size_settings.dart';
import 'package:eromi/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:eromi/features/library_browse/infrastructure/migrations/library_browse_shell_preference_migration.dart';
import 'package:eromi/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:eromi/features/comic/public/contracts.dart';
import 'package:eromi/features/series/public/contracts.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:eromi/features/library_browse/domain/browse/author_filter_preference_migration.dart';
import 'package:eromi/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_metadata_filter_selection.dart';
import 'package:eromi/features/library_browse/domain/browse/library_tri_state_pick.dart';
import 'package:eromi/features/library_browse/domain/browse/library_needs_metadata_only.dart';

import 'package:shared_preferences/shared_preferences.dart';

part 'library_browse_preferences_storage.dart';
part 'library_browse_author_filter_migration.dart';

class LibraryBrowsePreferencesRepositoryImpl
    implements LibraryBrowsePreferencesRepository {
  const LibraryBrowsePreferencesRepositoryImpl({
    required this._authors,
    this.loadChipIndex,
  });

  final AuthorRepository _authors;
  final Future<ChipBrowseIndex> Function()? loadChipIndex;

  Future<SharedPreferences> _prefsWithOwnerMigrations() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await migrateLibraryBrowseShellPreferences(prefs);
    return prefs;
  }

  Future<LibraryScopedPreferences> _scoped(String libraryId) async =>
      LibraryScopedPreferences(
        await SharedPreferences.getInstance(),
        libraryId,
      );

  @override
  Future<void> migrateLegacy(Iterable<String> libraryIds) async {
    final prefs = await SharedPreferences.getInstance();
    await LibraryScopedPreferences.migrate(
      prefs,
      libraryIds,
      _browseKeys,
      completionKey: 'library_browse_scoped_v1',
      prepare: () async {
        await migrateLegacyLibraryAgeRestriction(prefs);
        await migrateLegacyLibraryComicGrouping(prefs);
        await _migrateLegacyAuthorFilter(prefs, _authors);
      },
    );
  }

  @override
  Future<void> clearLibrary(String libraryId) =>
      _removeKeys(libraryId, _browseKeys);

  Future<void> _removeKeys(String libraryId, List<String> keys) async {
    final prefs = await _scoped(libraryId);
    try {
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // A rejected removal still mutates the SharedPreferences memory cache.
      await (await SharedPreferences.getInstance()).reload();
      rethrow;
    }
  }

  @override
  Future<LibraryComicBrowsePreferences> loadComicFilters(
    String libraryId,
  ) async {
    final prefs = await _scoped(libraryId);

    final loaded = LibraryComicBrowsePreferences(
      chips: ChipBrowse.decode(prefs.getString(_chipsKey))
          .groupBy(prefs.getInt(_groupKey)),
      ageRestriction: LibraryAgeRestrictionFilter.fromStorage(
        prefs.getString(_ageStorageKey),
      ),
      mediaTypeFilter: LibraryMediaTypeFilterSelection.fromStorage(
        prefs.getStringList(_mediaTypeStorageKey),
      ),
      tagFilter: LibraryMetadataFilterSelection.fromStorage(
        includeNames: prefs.getStringList(_tagIncludeStorageKey),
        excludeNames: prefs.getStringList(_tagExcludeStorageKey),
        includeModeName: prefs.getString(_tagIncludeModeStorageKey),
      ),
      authorFilter: LibraryMetadataFilterSelection.fromStorage(
        includeNames: prefs.getStringList(_authorIncludeStorageKey),
        excludeNames: prefs.getStringList(_authorExcludeStorageKey),
        includeModeName: prefs.getString(_authorIncludeModeStorageKey),
      ),
      needsMetadataOnly: LibraryNeedsMetadataOnly.fromStorage(
        prefs.getBool(LibraryNeedsMetadataOnly.storageKey),
      ),
      grouping: LibraryComicGrouping.fromStorage(
        prefs.getString(LibraryComicGrouping.storageKey),
      ),
      sortOption: _decodeComicSortOption(prefs.getString(_sortStorageKey)),
    );
    final loadIndex = loadChipIndex;
    if (loadIndex == null ||
        (!loaded.chips.isActive && !loaded.tagFilter.isActive)) {
      return loaded;
    }
    final index = await loadIndex();
    final tags = loaded.tagFilter.toFilterSets();
    final chips = index.restore(
      loaded.chips,
      legacy: [
        ('Tag', ChipMode.any, tags.any),
        ('Tag', ChipMode.all, tags.all),
        ('Tag', ChipMode.exclude, tags.exclude),
      ],
    );
    if (chips != loaded.chips || loaded.tagFilter.isActive) {
      await saveComicChips(libraryId, chips);
      if (loaded.tagFilter.isActive) {
        await saveComicTags(libraryId, const LibraryMetadataFilterSelection());
      }
    }
    return loaded.copyWith(
      chips: chips,
      tagFilter: const LibraryMetadataFilterSelection(),
    );
  }

  @override
  Future<void> saveComicChips(String libraryId, ChipBrowse value) async {
    final prefs = await _scoped(libraryId);
    await Future.wait([
      if (value.filters.isEmpty)
        prefs.remove(_chipsKey)
      else
        prefs.setString(_chipsKey, value.groupBy(null).encode()),
      if (value.groupCatalogId case final id?)
        prefs.setInt(_groupKey, id)
      else
        prefs.remove(_groupKey),
    ]);
  }

  @override
  Future<LibrarySeriesBrowsePreferences> loadSeriesFilters(
    String libraryId,
  ) async {
    final prefs = await _scoped(libraryId);
    return LibrarySeriesBrowsePreferences(
      ageRestriction: LibraryAgeRestrictionFilter.fromStorage(
        prefs.getString(kLibrarySeriesAgeRestrictionStorageKey),
      ),
      serializationStatusFilter: LibrarySerializationStatusFilter.fromStorage(
        prefs.getString(LibrarySerializationStatusFilter.storageKey),
      ),
      grouping: LibrarySeriesGrouping.fromStorage(
        prefs.getString(LibrarySeriesGrouping.storageKey),
      ),
      sortOption: decodeLibrarySeriesSortOption(
        prefs.getString(_seriesSortStorageKey),
      ),
    );
  }

  @override
  Future<void> saveComicAgeRestriction(
    String libraryId,
    LibraryAgeRestrictionFilter filter,
  ) async {
    final prefs = await _scoped(libraryId);

    if (filter == LibraryAgeRestrictionFilter.unrestricted) {
      await prefs.remove(_ageStorageKey);
    } else {
      await prefs.setString(_ageStorageKey, filter.name);
    }
  }

  @override
  Future<void> saveComicMediaTypes(
    String libraryId,
    LibraryMediaTypeFilterSelection updated,
  ) async {
    final prefs = await _scoped(libraryId);
    if (updated.selected.isEmpty) {
      await prefs.remove(_mediaTypeStorageKey);
    } else {
      await prefs.setStringList(_mediaTypeStorageKey, updated.toStorage());
    }
  }

  @override
  Future<void> saveNeedsMetadataOnly(String libraryId, bool enabled) async {
    final prefs = await _scoped(libraryId);
    if (enabled == LibraryNeedsMetadataOnly.defaultValue) {
      await prefs.remove(LibraryNeedsMetadataOnly.storageKey);
    } else {
      await prefs.setBool(LibraryNeedsMetadataOnly.storageKey, enabled);
    }
  }

  @override
  Future<void> saveComicGrouping(
    String libraryId,
    LibraryComicGrouping grouping,
  ) async {
    final prefs = await _scoped(libraryId);
    if (grouping == LibraryComicGrouping.defaultValue) {
      await prefs.remove(LibraryComicGrouping.storageKey);
    } else {
      await prefs.setString(LibraryComicGrouping.storageKey, grouping.name);
    }
  }

  @override
  Future<void> saveComicSort(
    String libraryId,
    LibraryComicSortOption next,
  ) async {
    final prefs = await _scoped(libraryId);
    if (_isDefaultComicSort(next)) {
      await prefs.remove(_sortStorageKey);
    } else {
      await prefs.setString(_sortStorageKey, _encodeComicSortOption(next));
    }
  }

  @override
  Future<void> resetComicFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  }) => _removeKeys(libraryId, [
    if (!keepGroupingAndSort) ..._comicLayoutKeys,
    ..._comicFilterKeys,
  ]);

  @override
  Future<void> saveComicTags(
    String libraryId,
    LibraryMetadataFilterSelection selection,
  ) async {
    await _writeMetadataSelection(
      await _scoped(libraryId),
      selection,
      keys: _tagStorageKeys,
    );
  }

  @override
  Future<void> saveComicAuthors(
    String libraryId,
    LibraryMetadataFilterSelection selection,
  ) async {
    await _writeMetadataSelection(
      await _scoped(libraryId),
      selection,
      keys: _authorStorageKeys,
    );
  }

  @override
  Future<void> saveSeriesAgeRestriction(
    String libraryId,
    LibraryAgeRestrictionFilter filter,
  ) async {
    final prefs = await _scoped(libraryId);
    if (filter == LibraryAgeRestrictionFilter.unrestricted) {
      await prefs.remove(kLibrarySeriesAgeRestrictionStorageKey);
    } else {
      await prefs.setString(
        kLibrarySeriesAgeRestrictionStorageKey,
        filter.name,
      );
    }
  }

  @override
  Future<void> saveSeriesSerializationStatus(
    String libraryId,
    LibrarySerializationStatusFilter filter,
  ) async {
    final prefs = await _scoped(libraryId);
    if (filter == LibrarySerializationStatusFilter.unrestricted) {
      await prefs.remove(LibrarySerializationStatusFilter.storageKey);
    } else {
      await prefs.setString(
        LibrarySerializationStatusFilter.storageKey,
        filter.name,
      );
    }
  }

  @override
  Future<void> saveSeriesGrouping(
    String libraryId,
    LibrarySeriesGrouping grouping,
  ) async {
    final prefs = await _scoped(libraryId);
    if (grouping == LibrarySeriesGrouping.defaultValue) {
      await prefs.remove(LibrarySeriesGrouping.storageKey);
    } else {
      await prefs.setString(LibrarySeriesGrouping.storageKey, grouping.name);
    }
  }

  @override
  Future<void> saveSeriesSort(
    String libraryId,
    LibrarySeriesSortOption next,
  ) async {
    final prefs = await _scoped(libraryId);
    if (next == kLibraryDefaultSeriesSortOption) {
      await prefs.remove(_seriesSortStorageKey);
    } else {
      await prefs.setString(
        _seriesSortStorageKey,
        encodeLibrarySeriesSortOption(next),
      );
    }
  }

  @override
  Future<void> resetSeriesFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  }) => _removeKeys(libraryId, [
    if (!keepGroupingAndSort) ..._seriesLayoutKeys,
    ..._seriesFilterKeys,
  ]);

  @override
  Future<LibraryTabPageSizeSettings> loadPageSizes(String libraryId) async {
    final prefs = await _scoped(libraryId);
    return (
      comics: normalizeLibraryPageSize(prefs.getInt(_comicsPageSizeStorageKey)),
      series: normalizeLibraryPageSize(prefs.getInt(_seriesPageSizeStorageKey)),
    );
  }

  @override
  Future<void> savePageSize(
    String libraryId,
    LibraryDisplayTarget target,
    int pageSize,
  ) async {
    final normalized = normalizeLibraryPageSize(pageSize);
    final prefs = await _scoped(libraryId);
    final key = switch (target) {
      LibraryDisplayTarget.comics => _comicsPageSizeStorageKey,
      LibraryDisplayTarget.series => _seriesPageSizeStorageKey,
    };
    if (normalized == kDefaultPageSize) {
      await prefs.remove(key);
    } else {
      await prefs.setInt(key, normalized);
    }
  }

  @override
  Future<LibraryBrowseShellPreferences> loadShellPreferences() async {
    final SharedPreferences prefs = await _prefsWithOwnerMigrations();
    final bool? preferRaw = prefs.getBool(
      LibraryBrowseShellPreferenceStorage.preferLibraryRootSeriesKey,
    );
    final String? targetRaw = prefs.getString(
      LibraryBrowseShellPreferenceStorage.defaultDisplayTargetKey,
    );
    return LibraryBrowseShellPreferences(
      preferLibraryRootSeries:
          preferRaw ??
          LibraryBrowseShellPreferences.defaultPreferLibraryRootSeries,
      defaultLibraryDisplayTarget:
          LibraryBrowseShellPreferenceStorage.decodeDisplayTarget(targetRaw),
    );
  }

  @override
  Future<void> savePreferLibraryRootSeries(bool value) async {
    final SharedPreferences prefs = await _prefsWithOwnerMigrations();
    if (value == LibraryBrowseShellPreferences.defaultPreferLibraryRootSeries) {
      await prefs.remove(
        LibraryBrowseShellPreferenceStorage.preferLibraryRootSeriesKey,
      );
    } else {
      await prefs.setBool(
        LibraryBrowseShellPreferenceStorage.preferLibraryRootSeriesKey,
        value,
      );
    }
  }

  @override
  Future<void> saveDefaultLibraryDisplayTarget(
    LibraryDisplayTarget target,
  ) async {
    final SharedPreferences prefs = await _prefsWithOwnerMigrations();
    if (target == LibraryBrowseShellPreferences.defaultDisplayTarget) {
      await prefs.remove(
        LibraryBrowseShellPreferenceStorage.defaultDisplayTargetKey,
      );
    } else {
      await prefs.setString(
        LibraryBrowseShellPreferenceStorage.defaultDisplayTargetKey,
        LibraryBrowseShellPreferenceStorage.encodeDisplayTarget(target),
      );
    }
  }
}
