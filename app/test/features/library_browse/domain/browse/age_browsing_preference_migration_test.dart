import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preference_migration.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preference_migration.dart';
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

    expect(
      prefs.getBool(AgeBrowsingPreferences.healthyModeStorageKey),
      isTrue,
    );
    final Map<String, dynamic> aggregate =
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!)
            as Map<String, dynamic>;
    expect(aggregate.containsKey('healthyMode'), isFalse);
    expect(aggregate['smartFacetMatchEnabled'], isFalse);
  });

  test('is idempotent when browse key already present', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AgeBrowsingPreferences.healthyModeStorageKey: true,
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'healthyMode': false,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateAgeBrowsingPreferences(prefs);
    await migrateAgeBrowsingPreferences(prefs);

    expect(
      prefs.getBool(AgeBrowsingPreferences.healthyModeStorageKey),
      isTrue,
    );
    final Map<String, dynamic> aggregate =
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!)
            as Map<String, dynamic>;
    expect(aggregate.containsKey('healthyMode'), isFalse);
  });

  test('does not invent disk defaults when sources are absent', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateAgeBrowsingPreferences(prefs);

    expect(
      prefs.containsKey(AgeBrowsingPreferences.healthyModeStorageKey),
      isFalse,
    );
  });
}
