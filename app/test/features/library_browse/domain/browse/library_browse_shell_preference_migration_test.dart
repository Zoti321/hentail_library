import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preference_migration.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('extracts shell prefs from app_setting_json and strips fields', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'version': 6,
        'preferLibraryRootSeries': false,
        'defaultLibraryDisplayTarget': 'series',
        'healthyMode': true,
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateLibraryBrowseShellPreferences(prefs);

    expect(
      prefs.getBool(
        LibraryBrowseShellPreferences.preferLibraryRootSeriesStorageKey,
      ),
      isFalse,
    );
    expect(
      prefs.getString(
        LibraryBrowseShellPreferences.defaultLibraryDisplayTargetStorageKey,
      ),
      'series',
    );
    final Map<String, dynamic> aggregate =
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!)
            as Map<String, dynamic>;
    expect(aggregate.containsKey('preferLibraryRootSeries'), isFalse);
    expect(aggregate.containsKey('defaultLibraryDisplayTarget'), isFalse);
    expect(aggregate['healthyMode'], isTrue);
  });

  test('is idempotent when browse keys already present', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      LibraryBrowseShellPreferences.preferLibraryRootSeriesStorageKey: false,
      LibraryBrowseShellPreferences.defaultLibraryDisplayTargetStorageKey:
          'series',
      kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object?>{
        'preferLibraryRootSeries': true,
        'defaultLibraryDisplayTarget': 'comics',
      }),
    });
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateLibraryBrowseShellPreferences(prefs);
    await migrateLibraryBrowseShellPreferences(prefs);

    expect(
      prefs.getBool(
        LibraryBrowseShellPreferences.preferLibraryRootSeriesStorageKey,
      ),
      isFalse,
    );
    expect(
      prefs.getString(
        LibraryBrowseShellPreferences.defaultLibraryDisplayTargetStorageKey,
      ),
      'series',
    );
    final Map<String, dynamic> aggregate =
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!)
            as Map<String, dynamic>;
    expect(aggregate.containsKey('preferLibraryRootSeries'), isFalse);
    expect(aggregate.containsKey('defaultLibraryDisplayTarget'), isFalse);
  });

  test('does not invent disk defaults when sources are absent', () async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    await migrateLibraryBrowseShellPreferences(prefs);

    expect(
      prefs.containsKey(
        LibraryBrowseShellPreferences.preferLibraryRootSeriesStorageKey,
      ),
      isFalse,
    );
    expect(
      prefs.containsKey(
        LibraryBrowseShellPreferences.defaultLibraryDisplayTargetStorageKey,
      ),
      isFalse,
    );
  });
}
