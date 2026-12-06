import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';

/// SharedPreferences keys for App preference persistence (ADR-0016).
abstract final class AppSettingStorageKeys {
  static const String aggregateJson = kAppSettingAggregateJsonStorageKey;
  static const String legacyImportAutoScan = 'legacy_import_auto_scan';
  static const String legacyImportResourceFormatCategories =
      'legacy_import_enabled_format_groups';
}
