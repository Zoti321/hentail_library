import 'package:hentai_library/shared/domain/models/enums.dart';

/// Library browse shell preferences (default tab + Series root-series pin).
///
/// Distinct from Comics/Series filter preferences. Owner storage lives under
/// SharedPreferences via [LibraryBrowsePreferencesRepository] (ADR-0081).
class LibraryBrowseShellPreferences {
  const LibraryBrowseShellPreferences({
    this.preferLibraryRootSeries = defaultPreferLibraryRootSeries,
    this.defaultLibraryDisplayTarget = defaultDisplayTarget,
  });

  static const bool defaultPreferLibraryRootSeries = true;
  static const LibraryDisplayTarget defaultDisplayTarget =
      LibraryDisplayTarget.comics;

  static const LibraryBrowseShellPreferences defaults =
      LibraryBrowseShellPreferences();

  /// Storage key for Series root-series preference (historical browse key).
  static const String preferLibraryRootSeriesStorageKey =
      'library_prefer_library_root_series';

  /// Storage key for Default library display target id (`comics` / `series`).
  static const String defaultLibraryDisplayTargetStorageKey =
      'library_default_display_target';

  final bool preferLibraryRootSeries;
  final LibraryDisplayTarget defaultLibraryDisplayTarget;

  LibraryBrowseShellPreferences copyWith({
    bool? preferLibraryRootSeries,
    LibraryDisplayTarget? defaultLibraryDisplayTarget,
  }) {
    return LibraryBrowseShellPreferences(
      preferLibraryRootSeries:
          preferLibraryRootSeries ?? this.preferLibraryRootSeries,
      defaultLibraryDisplayTarget:
          defaultLibraryDisplayTarget ?? this.defaultLibraryDisplayTarget,
    );
  }

  static LibraryDisplayTarget displayTargetFromStorage(String? raw) {
    return switch (raw) {
      'series' => LibraryDisplayTarget.series,
      _ => LibraryDisplayTarget.comics,
    };
  }

  static String displayTargetToStorage(LibraryDisplayTarget value) {
    return switch (value) {
      LibraryDisplayTarget.comics => 'comics',
      LibraryDisplayTarget.series => 'series',
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LibraryBrowseShellPreferences &&
            other.preferLibraryRootSeries == preferLibraryRootSeries &&
            other.defaultLibraryDisplayTarget == defaultLibraryDisplayTarget;
  }

  @override
  int get hashCode =>
      Object.hash(preferLibraryRootSeries, defaultLibraryDisplayTarget);
}
