import 'dart:convert';

import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Matches `AppSettingStorageKeys.aggregateJson` without importing app_settings.
const String kAppSettingAggregateJsonStorageKey = 'app_setting_json';

/// One-time migration of browse shell prefs out of AppSetting aggregate JSON.
///
/// Prefer-root storage reuses the historical browse key
/// (`library_prefer_library_root_series`). When that key is absent, extract
/// from `app_setting_json` if present. Display target uses a new browse key;
/// extract from aggregate when absent. Always strip both fields from the
/// aggregate after handling so AppSetting cannot resurrect them. Does not
/// invent disk defaults when no source exists.
Future<void> migrateLibraryBrowseShellPreferences(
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

  if (!prefs.containsKey(
    LibraryBrowseShellPreferences.preferLibraryRootSeriesStorageKey,
  )) {
    final Object? fromAggregate = aggregate?['preferLibraryRootSeries'];
    if (fromAggregate is bool) {
      await prefs.setBool(
        LibraryBrowseShellPreferences.preferLibraryRootSeriesStorageKey,
        fromAggregate,
      );
    }
  }

  if (!prefs.containsKey(
    LibraryBrowseShellPreferences.defaultLibraryDisplayTargetStorageKey,
  )) {
    final Object? fromAggregate = aggregate?['defaultLibraryDisplayTarget'];
    if (fromAggregate is String &&
        (fromAggregate == 'comics' || fromAggregate == 'series')) {
      await prefs.setString(
        LibraryBrowseShellPreferences.defaultLibraryDisplayTargetStorageKey,
        fromAggregate,
      );
    }
  }

  if (aggregate != null) {
    if (aggregate.containsKey('preferLibraryRootSeries')) {
      aggregate.remove('preferLibraryRootSeries');
      aggregateDirty = true;
    }
    if (aggregate.containsKey('defaultLibraryDisplayTarget')) {
      aggregate.remove('defaultLibraryDisplayTarget');
      aggregateDirty = true;
    }
  }

  if (aggregateDirty && aggregate != null) {
    await prefs.setString(
      kAppSettingAggregateJsonStorageKey,
      jsonEncode(aggregate),
    );
  }
}
