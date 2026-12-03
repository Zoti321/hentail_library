import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preference_migration.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('extracts smart facet from app_setting_json and strips field', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'version': 7,
        'smartFacetMatchEnabled': false,
        'healthyMode': true,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateComicSmartFacetMatchPreference(prefs);

    expect(prefs.getBool(ComicSmartFacetPreferences.storageKey), isFalse);
    final Map<String, dynamic> aggregate =
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!)
            as Map<String, dynamic>;
    expect(aggregate.containsKey('smartFacetMatchEnabled'), isFalse);
    expect(aggregate['healthyMode'], isTrue);
  });

  test('is idempotent when owner key already present', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      ComicSmartFacetPreferences.storageKey: false,
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'smartFacetMatchEnabled': true,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateComicSmartFacetMatchPreference(prefs);
    await migrateComicSmartFacetMatchPreference(prefs);

    expect(prefs.getBool(ComicSmartFacetPreferences.storageKey), isFalse);
    final Map<String, dynamic> aggregate =
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!)
            as Map<String, dynamic>;
    expect(aggregate.containsKey('smartFacetMatchEnabled'), isFalse);
  });

  test('does not invent disk defaults when sources are absent', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateComicSmartFacetMatchPreference(prefs);

    expect(
      prefs.containsKey(ComicSmartFacetPreferences.storageKey),
      isFalse,
    );
  });
}
