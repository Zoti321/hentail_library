/// Home library resource probe hint preference.
///
/// Only refreshes Home pending-resource alerts; never triggers Library sync
/// (ADR-0021 / ADR-0082). Orthogonal to alert-dismiss storage.
class HomeProbePreferences {
  const HomeProbePreferences({this.hintsEnabled = defaultHintsEnabled});

  static const bool defaultHintsEnabled = false;

  static const HomeProbePreferences defaults = HomeProbePreferences();

  static const String storageKey = 'home_library_resource_probe_hints_enabled';

  final bool hintsEnabled;

  HomeProbePreferences copyWith({bool? hintsEnabled}) {
    return HomeProbePreferences(
      hintsEnabled: hintsEnabled ?? this.hintsEnabled,
    );
  }

  static bool fromStorage(bool? raw) => raw ?? defaultHintsEnabled;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is HomeProbePreferences && other.hintsEnabled == hintsEnabled;
  }

  @override
  int get hashCode => hintsEnabled.hashCode;
}
