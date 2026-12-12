import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting_defaults.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting_migration.dart';
import 'package:hentai_library/features/app_settings/presentation/l10n/app_settings_l10n.dart';
import 'package:hentai_library/features/app_settings/presentation/patterns/settings/appearance_preference_schema.dart';
import 'package:hentai_library/l10n/app_localizations_en.dart';

void main() {
  final AppLocalizationsEn l10n = AppLocalizationsEn();

  group('Appearance preference schema contract', () {
    test('all appearance values survive JSON and migration unchanged', () {
      for (final theme in AppThemePreference.values) {
        for (final font in AppFontPreference.values) {
          for (final locale in AppLocalePreference.values) {
            final original = AppSetting(
              themePreference: theme,
              fontPreference: font,
              localePreference: locale,
            );
            final json = original.toJson();
            final before = Map<String, dynamic>.from(json);
            final migrated = migrateAppSettingJson(json);
            expect(AppSetting.fromJson(migrated), original);
            expect(migrateAppSettingJson(migrated), migrated);
            expect(json, before);
            for (final kind in AppearanceEnumPreferenceKind.values) {
              expect(
                AppearancePreferenceSchema.read(kind, original),
                switch (kind) {
                  AppearanceEnumPreferenceKind.theme => theme,
                  AppearanceEnumPreferenceKind.font => font,
                  AppearanceEnumPreferenceKind.locale => locale,
                },
              );
            }
          }
        }
      }
    });

    test(
      'legacy migration preserves explicit appearance choices and input',
      () {
        for (final color in AppColorSchemePreference.values) {
          for (final dynamicColor in [false, true]) {
            final original = AppSetting(
              themePreference: AppThemePreference.dark,
              fontPreference: AppFontPreference.miSans,
              localePreference: AppLocalePreference.en,
              colorSchemePreference: color,
              useDynamicColor: dynamicColor,
            );
            final legacy = original.toJson()..['version'] = 3;
            final before = Map<String, dynamic>.from(legacy);
            final migrated = migrateAppSettingJson(legacy);
            expect(AppSetting.fromJson(migrated), original);
            expect(legacy, before);
            expect(migrateAppSettingJson(migrated), migrated);
          }
        }
      },
    );

    test('missing appearance keys use the same defaults as new settings', () {
      final legacy = <String, dynamic>{'version': 3};
      final restored = AppSetting.fromJson(legacy);
      final fresh = AppSetting();
      for (final kind in AppearanceEnumPreferenceKind.values) {
        expect(
          AppearancePreferenceSchema.read(kind, restored),
          AppearancePreferenceSchema.read(kind, fresh),
        );
      }
      expect(restored.colorSchemePreference, fresh.colorSchemePreference);
      expect(restored.useDynamicColor, fresh.useDynamicColor);
      expect(legacy, {'version': 3});
    });

    test('order covers every AppearanceEnumPreferenceKind exactly once', () {
      expect(
        kAppearanceEnumPreferenceOrder.toSet(),
        AppearanceEnumPreferenceKind.values.toSet(),
      );
      expect(
        kAppearanceEnumPreferenceOrder.length,
        AppearanceEnumPreferenceKind.values.length,
      );
    });

    test('jsonKeys match schema helpers and migration fill keys', () {
      for (final AppearanceEnumPreferenceKind kind
          in AppearanceEnumPreferenceKind.values) {
        expect(
          AppearancePreferenceSchema.jsonKeys,
          contains(AppearancePreferenceSchema.jsonKey(kind)),
        );
      }
      final Map<String, dynamic> migrated = migrateAppSettingJson(
        <String, dynamic>{'version': 3},
      );
      expect(
        migrated['fontPreference'],
        AppSettingDefaults.fontPreferenceJsonId,
      );
      expect(migrated['version'], AppSettingDefaults.schemaVersion);
    });

    test('defaults match fresh AppSetting aggregate', () {
      final AppSetting setting = AppSetting();
      expect(setting.version, AppSettingDefaults.schemaVersion);
      expect(setting.themePreference, AppSettingDefaults.themePreference);
      expect(
        setting.colorSchemePreference,
        AppSettingDefaults.colorSchemePreference,
      );
      expect(setting.useDynamicColor, AppSettingDefaults.useDynamicColor);
      expect(setting.localePreference, AppSettingDefaults.localePreference);
      expect(setting.fontPreference, AppSettingDefaults.fontPreference);
      expect(
        setting.toJson()['fontPreference'],
        AppSettingDefaults.fontPreferenceJsonId,
      );
    });

    test('schema read/fallback round-trip for each kind', () {
      final AppSetting setting = AppSetting();
      for (final AppearanceEnumPreferenceKind kind
          in AppearanceEnumPreferenceKind.values) {
        expect(
          AppearancePreferenceSchema.read(kind, setting),
          AppearancePreferenceSchema.fallback(kind),
        );
        expect(AppearancePreferenceSchema.leading(kind), isA<IconData>());
        expect(AppearancePreferenceSchema.titleOf(kind, l10n), isNotEmpty);
      }
    });

    test('l10n labels resolve for every theme/font/locale value', () {
      for (final AppThemePreference value in AppThemePreference.values) {
        expect(l10n.themePreferenceLabel(value), isNotEmpty);
      }
      for (final AppFontPreference value in AppFontPreference.values) {
        expect(l10n.fontPreferenceLabel(value), isNotEmpty);
      }
      for (final AppLocalePreference value in AppLocalePreference.values) {
        expect(l10n.localePreferenceLabel(value), isNotEmpty);
      }
    });
  });
}
