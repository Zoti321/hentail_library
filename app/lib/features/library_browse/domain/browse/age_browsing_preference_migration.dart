import 'dart:convert';

import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preference_migration.dart'
    show kAppSettingAggregateJsonStorageKey;
import 'package:shared_preferences/shared_preferences.dart';

/// One-time migration of Healthy mode out of AppSetting aggregate JSON.
///
/// When browse key is absent, extract from `app_setting_json` if present.
/// Always strip the field from the aggregate. Does not invent disk defaults.
Future<void> migrateAgeBrowsingPreferences(SharedPreferences prefs) async {
  final String? raw = prefs.getString(kAppSettingAggregateJsonStorageKey);
  Map<String, dynamic>? aggregate;
  if (raw != null && raw.isNotEmpty) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      aggregate = Map<String, dynamic>.from(decoded);
    }
  }

  bool aggregateDirty = false;

  if (!prefs.containsKey(AgeBrowsingPreferences.healthyModeStorageKey)) {
    final Object? fromAggregate = aggregate?['healthyMode'];
    if (fromAggregate is bool) {
      await prefs.setBool(
        AgeBrowsingPreferences.healthyModeStorageKey,
        fromAggregate,
      );
    }
  }

  if (aggregate != null && aggregate.containsKey('healthyMode')) {
    aggregate.remove('healthyMode');
    aggregateDirty = true;
  }

  if (aggregateDirty && aggregate != null) {
    await prefs.setString(
      kAppSettingAggregateJsonStorageKey,
      jsonEncode(aggregate),
    );
  }
}
