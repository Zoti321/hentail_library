import 'dart:convert';

import 'package:hentai_library/features/library_browse/infrastructure/preferences/age_browsing_preference_storage.dart';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/infrastructure/migrations/age_browsing_preference_migration.dart';

import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('extracts healthyMode from app_setting_json and strips field', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'version': 7,
        'healthyMode': true,
        'smartFacetMatchEnabled': false,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateAgeBrowsingPreferences(prefs);

    expect(prefs.getBool(kHealthyModeStorageKey), isTrue);
    final Map<String, dynamic> aggregate = jsonDecode(
      prefs.getString(kAppSettingAggregateJsonStorageKey)!,
    ) as Map<String, dynamic>;
    expect(aggregate.containsKey('healthyMode'), isFalse);
    expect(aggregate['smartFacetMatchEnabled'], isFalse);
  });

  test('is idempotent when browse key already present', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kHealthyModeStorageKey: true,
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'healthyMode': false,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateAgeBrowsingPreferences(prefs);
    await migrateAgeBrowsingPreferences(prefs);

    expect(prefs.getBool(kHealthyModeStorageKey), isTrue);
    final Map<String, dynamic> aggregate = jsonDecode(
      prefs.getString(kAppSettingAggregateJsonStorageKey)!,
    ) as Map<String, dynamic>;
    expect(aggregate.containsKey('healthyMode'), isFalse);
  });

  test('does not invent disk defaults when sources are absent', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateAgeBrowsingPreferences(prefs);

    expect(prefs.containsKey(kHealthyModeStorageKey), isFalse);
  });
}
