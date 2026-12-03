/// Comic Smart facet match preference (metadata form candidate ranking).
///
/// Owner storage reuses the historical SharedPreferences key
/// `smart_facet_match_enabled` (ADR-0082; reverses ADR-0046 absorption).
class ComicSmartFacetPreferences {
  const ComicSmartFacetPreferences({this.enabled = defaultEnabled});

  static const bool defaultEnabled = true;

  static const ComicSmartFacetPreferences defaults =
      ComicSmartFacetPreferences();

  /// Historical comic-side key (also used before AppSetting absorption).
  static const String storageKey = 'smart_facet_match_enabled';

  final bool enabled;

  ComicSmartFacetPreferences copyWith({bool? enabled}) {
    return ComicSmartFacetPreferences(enabled: enabled ?? this.enabled);
  }

  static bool fromStorage(bool? raw) => raw ?? defaultEnabled;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ComicSmartFacetPreferences && other.enabled == enabled;
  }

  @override
  int get hashCode => enabled.hashCode;
}
