/// Age browsing policy preferences (Healthy mode).
///
/// Distinct from Tab drawer [LibraryAgeRestrictionFilter] and from
/// [LibraryBrowseShellPreferences]. Owner storage: SharedPreferences via
/// [LibraryBrowsePreferencesRepository] (ADR-0082).
class AgeBrowsingPreferences {
  const AgeBrowsingPreferences({this.healthyMode = defaultHealthyMode});

  static const bool defaultHealthyMode = false;

  static const AgeBrowsingPreferences defaults = AgeBrowsingPreferences();

  /// Storage key for Healthy mode (hide r18 Comics without mutating ratings).
  static const String healthyModeStorageKey = 'library_healthy_mode';

  final bool healthyMode;

  AgeBrowsingPreferences copyWith({bool? healthyMode}) {
    return AgeBrowsingPreferences(
      healthyMode: healthyMode ?? this.healthyMode,
    );
  }

  static bool healthyModeFromStorage(bool? raw) => raw ?? defaultHealthyMode;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AgeBrowsingPreferences && other.healthyMode == healthyMode;
  }

  @override
  int get hashCode => healthyMode.hashCode;
}
