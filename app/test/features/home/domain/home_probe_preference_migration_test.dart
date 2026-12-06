import 'dart:convert';

import 'package:hentai_library/features/home/infrastructure/preferences/home_probe_preference_storage.dart';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/home/infrastructure/migrations/home_probe_preference_migration.dart';

import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('extracts probe hints from app_setting_json and strips field', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'version': 7,
        'libraryResourceProbeHintsEnabled': true,
        'healthyMode': true,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateHomeProbePreferences(prefs);

    expect(prefs.getBool(kHomeProbeHintsStorageKey), isTrue);
    final Map<String, dynamic> aggregate = jsonDecode(
      prefs.getString(kAppSettingAggregateJsonStorageKey)!,
    ) as Map<String, dynamic>;
    expect(aggregate.containsKey('libraryResourceProbeHintsEnabled'), isFalse);
    expect(aggregate['healthyMode'], isTrue);
  });

  test('is idempotent when owner key already present', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kHomeProbeHintsStorageKey: true,
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'libraryResourceProbeHintsEnabled': false,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateHomeProbePreferences(prefs);
    await migrateHomeProbePreferences(prefs);

    expect(prefs.getBool(kHomeProbeHintsStorageKey), isTrue);
    final Map<String, dynamic> aggregate = jsonDecode(
      prefs.getString(kAppSettingAggregateJsonStorageKey)!,
    ) as Map<String, dynamic>;
    expect(aggregate.containsKey('libraryResourceProbeHintsEnabled'), isFalse);
  });

  test('does not invent disk defaults when sources are absent', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateHomeProbePreferences(prefs);

    expect(prefs.containsKey(kHomeProbeHintsStorageKey), isFalse);
  });
}
