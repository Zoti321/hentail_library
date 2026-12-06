import 'package:hentai_library/shared/domain/models/enums.dart';

/// Library browse shell preferences (default tab + Series root-series pin).
///
/// Distinct from Comics/Series filter preferences. Persistence belongs to the
/// owner adapter behind [LibraryBrowsePreferencesRepository] (ADR-0081).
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
