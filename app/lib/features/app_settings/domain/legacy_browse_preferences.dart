/// 旧版「智能匹配」独立 SharedPreferences 键（已并入 AppSetting，ADR-0046）。
///
/// Prefer-root Series browse preference returned to `library_browse` owner
/// storage (ADR-0081); do not re-absorb into AppSetting.
abstract final class LegacySmartFacetMatchPreference {
  static const String storageKey = 'smart_facet_match_enabled';

  static const bool defaultValue = true;

  static bool fromStorage(bool? raw) => raw ?? defaultValue;
}
