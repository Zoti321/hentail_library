import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

const String kAppSettingAggregateJsonStorageKey = 'app_setting_json';

/// Serializes aggregate edits across settings saves and owner migrations.
abstract final class AppSettingJsonStorage {
  static Future<void> _tail = Future<void>.value();

  static Future<void> update(
    SharedPreferences prefs,
    Future<void> Function(Map<String, dynamic> aggregate) edit,
  ) {
    final Future<void> result = _updateAfter(_tail, prefs, edit);
    // A failed edit must not block subsequent saves or migration retries.
    _tail = _ignoreFailure(result);
    return result;
  }

  static Future<void> _updateAfter(
    Future<void> previousUpdate,
    SharedPreferences prefs,
    Future<void> Function(Map<String, dynamic> aggregate) edit,
  ) async {
    await previousUpdate;
    final String? raw = prefs.getString(kAppSettingAggregateJsonStorageKey);
    final Object? decoded = raw == null || raw.isEmpty ? null : jsonDecode(raw);
    final Map<String, dynamic> aggregate = decoded is Map<String, dynamic>
        ? Map<String, dynamic>.of(decoded)
        : <String, dynamic>{};
    final String before = jsonEncode(aggregate);
    await edit(aggregate);
    final String after = jsonEncode(aggregate);
    if (after != before &&
        !await prefs.setString(kAppSettingAggregateJsonStorageKey, after)) {
      throw StateError('Failed to persist app settings JSON');
    }
  }

  static Future<void> _ignoreFailure(Future<void> future) async {
    try {
      await future;
    } on Object {
      // Failed edits must not block subsequent saves or migration retries.
    }
  }
}
