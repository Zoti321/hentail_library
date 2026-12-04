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
    final Future<void> result = _tail.then((_) async {
      final String? raw = prefs.getString(kAppSettingAggregateJsonStorageKey);
      final Object? decoded = raw == null || raw.isEmpty
          ? null
          : jsonDecode(raw);
      final Map<String, dynamic> aggregate = decoded is Map<String, dynamic>
          ? Map<String, dynamic>.of(decoded)
          : <String, dynamic>{};
      final String before = jsonEncode(aggregate);
      await edit(aggregate);
      final String after = jsonEncode(aggregate);
      if (after != before) {
        if (!await prefs.setString(kAppSettingAggregateJsonStorageKey, after)) {
          throw StateError('Failed to persist app settings JSON');
        }
      }
    });
    // A failed edit must not block subsequent saves or migration retries.
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
