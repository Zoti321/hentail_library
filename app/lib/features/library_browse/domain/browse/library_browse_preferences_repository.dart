import 'package:eromi/shared/domain/library/chip_browse.dart' show ChipBrowse;
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/domain/models/value_objects/library_tab_page_size_settings.dart';
import 'package:eromi/features/comic/public/library_comic_browse_rules.dart';
import 'package:eromi/features/series/public/library_series_browse_rules.dart';
import 'package:eromi/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_metadata_filter_selection.dart';

abstract interface class LibraryBrowsePreferencesRepository {
  /// Seed every existing Library before exposing the catalog or adding Libraries.
  Future<void> migrateLegacy(Iterable<String> libraryIds);

  Future<void> clearLibrary(String libraryId);

  Future<LibraryComicBrowsePreferences> loadComicFilters(String libraryId);
  Future<LibrarySeriesBrowsePreferences> loadSeriesFilters(String libraryId);

  Future<LibraryBrowseShellPreferences> loadShellPreferences();
  Future<void> savePreferLibraryRootSeries(bool value);
  Future<void> saveDefaultLibraryDisplayTarget(LibraryDisplayTarget target);

  Future<void> saveComicAgeRestriction(
    String libraryId,
    LibraryAgeRestrictionFilter filter,
  );
  Future<void> saveComicMediaTypes(
    String libraryId,
    LibraryMediaTypeFilterSelection selection,
  );
  Future<void> saveComicChips(String libraryId, ChipBrowse value);
  Future<void> saveComicTags(
    String libraryId,
    LibraryMetadataFilterSelection selection,
  );
  Future<void> saveComicAuthors(
    String libraryId,
    LibraryMetadataFilterSelection selection,
  );
  Future<void> saveNeedsMetadataOnly(String libraryId, bool enabled);
  Future<void> saveComicGrouping(
    String libraryId,
    LibraryComicGrouping grouping,
  );
  Future<void> saveComicSort(String libraryId, LibraryComicSortOption option);
  Future<void> resetComicFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  });

  Future<void> saveSeriesAgeRestriction(
    String libraryId,
    LibraryAgeRestrictionFilter filter,
  );
  Future<void> saveSeriesSerializationStatus(
    String libraryId,
    LibrarySerializationStatusFilter filter,
  );
  Future<void> saveSeriesGrouping(
    String libraryId,
    LibrarySeriesGrouping grouping,
  );
  Future<void> saveSeriesSort(String libraryId, LibrarySeriesSortOption option);
  Future<void> resetSeriesFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  });

  Future<LibraryTabPageSizeSettings> loadPageSizes(String libraryId);
  Future<void> savePageSize(
    String libraryId,
    LibraryDisplayTarget target,
    int pageSize,
  );
}
