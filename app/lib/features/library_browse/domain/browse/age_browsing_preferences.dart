/// Age browsing policy preferences (Healthy mode).
///
/// Distinct from Tab drawer [LibraryAgeRestrictionFilter] and from
/// [LibraryBrowseShellPreferences]. Persistence belongs to the owner adapter
/// behind [LibraryBrowsePreferencesRepository] (ADR-0082).
class AgeBrowsingPreferences {
  const AgeBrowsingPreferences({this.healthyMode = defaultHealthyMode});

  static const bool defaultHealthyMode = false;

  static const AgeBrowsingPreferences defaults = AgeBrowsingPreferences();

  final bool healthyMode;

  AgeBrowsingPreferences copyWith({bool? healthyMode}) {
    return AgeBrowsingPreferences(healthyMode: healthyMode ?? this.healthyMode);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AgeBrowsingPreferences && other.healthyMode == healthyMode;
  }

  @override
  int get hashCode => healthyMode.hashCode;
}
