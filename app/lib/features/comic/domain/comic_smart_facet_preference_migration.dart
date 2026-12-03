import 'dart:convert';

import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Matches `AppSettingStorageKeys.aggregateJson` without importing app_settings.
const String kAppSettingAggregateJsonStorageKey = 'app_setting_json';

/// One-time migration of Smart facet match out of AppSetting aggregate JSON.
///
/// Reuses historical key `smart_facet_match_enabled`. When that key is absent,
/// extract from `app_setting_json` if present. Always strip the field from the
/// aggregate after handling. Does not invent disk defaults when sources are
/// missing.
Future<void> migrateComicSmartFacetMatchPreference(
  SharedPreferences prefs,
) async {
  final String? raw = prefs.getString(kAppSettingAggregateJsonStorageKey);
  Map<String, dynamic>? aggregate;
  if (raw != null && raw.isNotEmpty) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      aggregate = Map<String, dynamic>.from(decoded);
    }
  }

  bool aggregateDirty = false;

  if (!prefs.containsKey(ComicSmartFacetPreferences.storageKey)) {
    final Object? fromAggregate = aggregate?['smartFacetMatchEnabled'];
    if (fromAggregate is bool) {
      await prefs.setBool(
        ComicSmartFacetPreferences.storageKey,
        fromAggregate,
      );
    }
  }

  if (aggregate != null && aggregate.containsKey('smartFacetMatchEnabled')) {
    aggregate.remove('smartFacetMatchEnabled');
    aggregateDirty = true;
  }

  if (aggregateDirty && aggregate != null) {
    await prefs.setString(
      kAppSettingAggregateJsonStorageKey,
      jsonEncode(aggregate),
    );
  }
}
