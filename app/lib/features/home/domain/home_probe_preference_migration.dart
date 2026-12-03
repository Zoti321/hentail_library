import 'dart:convert';

import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Matches `AppSettingStorageKeys.aggregateJson` without importing app_settings.
const String kAppSettingAggregateJsonStorageKey = 'app_setting_json';

/// One-time migration of probe hints out of AppSetting aggregate JSON.
///
/// When owner key is absent, extract from `app_setting_json` if present.
/// Always strip the field from the aggregate. Does not invent disk defaults.
Future<void> migrateHomeProbePreferences(SharedPreferences prefs) async {
  final String? raw = prefs.getString(kAppSettingAggregateJsonStorageKey);
  Map<String, dynamic>? aggregate;
  if (raw != null && raw.isNotEmpty) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      aggregate = Map<String, dynamic>.from(decoded);
    }
  }

  bool aggregateDirty = false;

  if (!prefs.containsKey(HomeProbePreferences.storageKey)) {
    final Object? fromAggregate =
        aggregate?['libraryResourceProbeHintsEnabled'];
    if (fromAggregate is bool) {
      await prefs.setBool(HomeProbePreferences.storageKey, fromAggregate);
    }
  }

  if (aggregate != null &&
      aggregate.containsKey('libraryResourceProbeHintsEnabled')) {
    aggregate.remove('libraryResourceProbeHintsEnabled');
    aggregateDirty = true;
  }

  if (aggregateDirty && aggregate != null) {
    await prefs.setString(
      kAppSettingAggregateJsonStorageKey,
      jsonEncode(aggregate),
    );
  }
}
