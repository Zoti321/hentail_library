import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/library_tab_page_size_settings.dart';

/// Minimal repository fake that only implements shell preference APIs.
class FakeLibraryBrowseShellPreferencesRepository
    implements LibraryBrowsePreferencesRepository {
  FakeLibraryBrowseShellPreferencesRepository({
    LibraryBrowseShellPreferences? initial,
  }) : _shell = initial ?? LibraryBrowseShellPreferences.defaults;

  LibraryBrowseShellPreferences _shell;

  @override
  Future<LibraryBrowseShellPreferences> loadShellPreferences() async => _shell;

  @override
  Future<void> savePreferLibraryRootSeries(bool value) async {
    _shell = _shell.copyWith(preferLibraryRootSeries: value);
  }

  @override
  Future<void> saveDefaultLibraryDisplayTarget(
    LibraryDisplayTarget target,
  ) async {
    _shell = _shell.copyWith(defaultLibraryDisplayTarget: target);
  }

  @override
  Future<LibraryComicBrowsePreferences> loadComicFilters(
    String libraryId,
  ) async => LibraryComicBrowsePreferences.defaults;

  @override
  Future<LibrarySeriesBrowsePreferences> loadSeriesFilters(
    String libraryId,
  ) async => LibrarySeriesBrowsePreferences.defaults;

  @override
  Future<LibraryTabPageSizeSettings> loadPageSizes(String libraryId) async =>
      (comics: 20, series: 20);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
