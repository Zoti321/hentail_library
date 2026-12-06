/// Comic Smart facet match preference (metadata form candidate ranking).
///
/// Owned by Comic; persistence and legacy migration belong to its adapters
/// (ADR-0082; reverses ADR-0046 absorption).
class ComicSmartFacetPreferences {
  const ComicSmartFacetPreferences({this.enabled = defaultEnabled});

  static const bool defaultEnabled = true;

  static const ComicSmartFacetPreferences defaults =
      ComicSmartFacetPreferences();

  final bool enabled;

  ComicSmartFacetPreferences copyWith({bool? enabled}) {
    return ComicSmartFacetPreferences(enabled: enabled ?? this.enabled);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ComicSmartFacetPreferences && other.enabled == enabled;
  }

  @override
  int get hashCode => enabled.hashCode;
}
