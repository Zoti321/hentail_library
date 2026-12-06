import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';

abstract final class LibraryBrowseShellPreferenceStorage {
  static const String preferLibraryRootSeriesKey =
      'library_prefer_library_root_series';
  static const String defaultDisplayTargetKey =
      'library_default_display_target';

  static LibraryDisplayTarget decodeDisplayTarget(String? raw) => switch (raw) {
    'series' => LibraryDisplayTarget.series,
    _ => LibraryBrowseShellPreferences.defaultDisplayTarget,
  };

  static String encodeDisplayTarget(LibraryDisplayTarget value) =>
      switch (value) {
        LibraryDisplayTarget.comics => 'comics',
        LibraryDisplayTarget.series => 'series',
      };
}
