import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/app_settings/infrastructure/repositories/app_setting_repository_impl.dart';
import 'package:hentai_library/features/app_settings/infrastructure/repositories/app_setting_storage.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/comic/infrastructure/migrations/comic_smart_facet_preference_migration.dart';
import 'package:hentai_library/features/home/infrastructure/migrations/home_probe_preference_migration.dart';
import 'package:hentai_library/features/library_browse/infrastructure/migrations/age_browsing_preference_migration.dart';
import 'package:hentai_library/features/library_browse/infrastructure/migrations/library_browse_shell_preference_migration.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryLegacySettingsJsonFile implements LegacySettingsJsonFile {
  _MemoryLegacySettingsJsonFile([this._content]);

  String? _content;

  @override
  Future<bool> exists() async => _content != null;

  @override
  Future<String> readAsString() async => _content!;

  @override
  Future<void> delete() async {
    _content = null;
  }
}

void main() {
  group('AppSettingRepositoryImpl', () {
    const Map<String, Object> ownerFields = <String, Object>{
      'preferLibraryRootSeries': false,
      'defaultLibraryDisplayTarget': 'series',
      'smartFacetMatchEnabled': false,
      'healthyMode': true,
      'libraryResourceProbeHintsEnabled': true,
    };

    Future<void> migrateOwners(SharedPreferences prefs) =>
        Future.wait(<Future<void>>[
          migrateLibraryBrowseShellPreferences(prefs),
          migrateAgeBrowsingPreferences(prefs),
          migrateComicSmartFacetMatchPreference(prefs),
          migrateHomeProbePreferences(prefs),
        ]);

    void expectMigratedOwners(SharedPreferences prefs) {
      expect(prefs.getBool('library_prefer_library_root_series'), isFalse);
      expect(prefs.getString('library_default_display_target'), 'series');
      expect(prefs.getBool('smart_facet_match_enabled'), isFalse);
      expect(prefs.getBool('library_healthy_mode'), isTrue);
      expect(
        prefs.getBool('home_library_resource_probe_hints_enabled'),
        isTrue,
      );
      final Map<String, dynamic> aggregate = jsonDecode(
        prefs.getString(AppSettingStorageKeys.aggregateJson)!,
      ) as Map<String, dynamic>;
      for (final String field in ownerFields.keys) {
        expect(aggregate.containsKey(field), isFalse, reason: field);
      }
    }

    test(
      'legacy owner preferences survive import and an early settings save',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final legacyFile = _MemoryLegacySettingsJsonFile(
          jsonEncode(<String, Object>{
            'themePreference': 'dark',
            ...ownerFields,
          }),
        );
        final repo = AppSettingRepositoryImpl(
          sharedPreferences: prefs,
          legacySettingsFile: legacyFile,
        );

        final AppSetting loaded = await repo.load();
        expect(await legacyFile.exists(), isFalse);
        await repo.save(
          loaded.copyWith(localePreference: AppLocalePreference.en),
        );
        await migrateOwners(prefs);

        expectMigratedOwners(prefs);
        final AppSetting reloaded = await repo.load();
        expect(reloaded.themePreference, AppThemePreference.dark);
        expect(reloaded.localePreference, AppLocalePreference.en);
      },
    );

    test(
      'concurrent owner migrations and settings saves preserve all fields',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{
          AppSettingStorageKeys.aggregateJson: jsonEncode(<String, Object>{
            'version': 6,
            'themePreference': 'dark',
            ...ownerFields,
          }),
        });
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final repo = AppSettingRepositoryImpl(
          sharedPreferences: prefs,
          legacySettingsFile: _MemoryLegacySettingsJsonFile(),
        );
        final AppSetting loaded = await repo.load();

        await Future.wait(<Future<void>>[
          migrateOwners(prefs),
          repo.save(loaded.copyWith(localePreference: AppLocalePreference.en)),
        ]);
        expectMigratedOwners(prefs);
        expect((await repo.load()).localePreference, AppLocalePreference.en);

        // Returning to the default removes the key; old JSON must not resurrect it.
        await prefs.remove('smart_facet_match_enabled');
        await migrateOwners(prefs);
        expect(prefs.containsKey('smart_facet_match_enabled'), isFalse);
      },
    );

    test('load imports legacy settings.json into SharedPreferences and deletes file', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final _MemoryLegacySettingsJsonFile legacyFile =
          _MemoryLegacySettingsJsonFile(
            jsonEncode(<String, dynamic>{
              'themePreference': 'dark',
              'autoScan': true,
              'enabledFormatGroups': <String>['pdf'],
            }),
          );
      final AppSettingRepositoryImpl repo = AppSettingRepositoryImpl(
        sharedPreferences: prefs,
        legacySettingsFile: legacyFile,
      );

      final AppSetting loaded = await repo.load();

      expect(loaded.themePreference, AppThemePreference.dark);
      expect(await legacyFile.exists(), isFalse);
      expect(prefs.containsKey(AppSettingStorageKeys.aggregateJson), isTrue);
      expect(prefs.getBool(AppSettingStorageKeys.legacyImportAutoScan), isTrue);
      expect(
        prefs.getString(
          AppSettingStorageKeys.legacyImportResourceFormatCategories,
        ),
        jsonEncode(<String>['pdf']),
      );
    });

    test('second load is idempotent and does not re-import', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final _MemoryLegacySettingsJsonFile legacyFile =
          _MemoryLegacySettingsJsonFile(
            jsonEncode(<String, dynamic>{'themePreference': 'light'}),
          );
      final AppSettingRepositoryImpl repo = AppSettingRepositoryImpl(
        sharedPreferences: prefs,
        legacySettingsFile: legacyFile,
      );

      await repo.load();
      legacyFile._content = jsonEncode(<String, dynamic>{
        'themePreference': 'dark',
      });
      final AppSetting second = await repo.load();

      expect(second.themePreference, AppThemePreference.light);
    });

    test('save round-trips through SharedPreferences aggregate key', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final AppSettingRepositoryImpl repo = AppSettingRepositoryImpl(
        sharedPreferences: prefs,
        legacySettingsFile: _MemoryLegacySettingsJsonFile(),
      );
      final AppSetting setting = AppSetting(
        themePreference: AppThemePreference.dark,
        localePreference: AppLocalePreference.en,
        readerAutoPlayIntervalSeconds: 9,
      );

      await repo.save(setting);
      final AppSetting loaded = await repo.load();

      expect(loaded.themePreference, AppThemePreference.dark);
      expect(loaded.localePreference, AppLocalePreference.en);
      expect(loaded.readerAutoPlayIntervalSeconds, 9);
      expect(loaded.toJson().containsKey('enabledFormatGroups'), isFalse);
    });

    test('peekLegacy reads staged payload after import', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final _MemoryLegacySettingsJsonFile legacyFile =
          _MemoryLegacySettingsJsonFile(
            jsonEncode(<String, dynamic>{
              'autoScan': true,
              'enabledFormatGroups': <String>['epub', 'archive'],
            }),
          );
      final AppSettingRepositoryImpl repo = AppSettingRepositoryImpl(
        sharedPreferences: prefs,
        legacySettingsFile: legacyFile,
      );
      await repo.load();

      expect(await repo.peekLegacyAutoScan(), isTrue);
      expect(
        (await repo.peekLegacyResourceFormatPayload())?.enabledFormatGroups,
        <String>['epub', 'archive'],
      );
    });
  });
}
