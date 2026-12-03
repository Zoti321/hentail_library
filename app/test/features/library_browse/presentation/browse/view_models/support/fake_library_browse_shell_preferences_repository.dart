import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/library_tab_page_size_settings.dart';

/// Minimal repository fake that only implements shell / age preference APIs.
class FakeLibraryBrowseShellPreferencesRepository
    implements LibraryBrowsePreferencesRepository {
  FakeLibraryBrowseShellPreferencesRepository({
    LibraryBrowseShellPreferences? initial,
    AgeBrowsingPreferences? ageBrowsing,
  }) : _shell = initial ?? LibraryBrowseShellPreferences.defaults,
       _age = ageBrowsing ?? AgeBrowsingPreferences.defaults;

  LibraryBrowseShellPreferences _shell;
  AgeBrowsingPreferences _age;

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
  Future<AgeBrowsingPreferences> loadAgeBrowsingPreferences() async => _age;

  @override
  Future<void> saveHealthyMode(bool value) async {
    _age = _age.copyWith(healthyMode: value);
  }

  @override
  Future<LibraryComicBrowsePreferences> loadComicFilters() async =>
      LibraryComicBrowsePreferences.defaults;

  @override
  Future<LibrarySeriesBrowsePreferences> loadSeriesFilters() async =>
      LibrarySeriesBrowsePreferences.defaults;

  @override
  Future<LibraryTabPageSizeSettings> loadPageSizes() async =>
      (comics: 20, series: 20);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
