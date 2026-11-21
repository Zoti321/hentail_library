import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/app_settings/public.dart';

void main() {
  test('public barrel exports schema, state and UI', () {
    expect(AppSetting, isNotNull);
    expect(AppThemePreference, isNotNull);
    expect(AppColorSchemePreference, isNotNull);
    expect(AppLocalePreference, isNotNull);
    expect(AppSettingRepository, isNotNull);
    expect(ReadingPreferenceSchema, isNotNull);
    expect(readingPreferencesRecordOf, isNotNull);
    expect(readingPreferencesRecordProvider, isNotNull);
    expect(readingPreferencesControllerProvider, isNotNull);
    expect(appSettingsProvider, isNotNull);
    expect(appSettingRepositoryProvider, isNotNull);
    expect(installedAppVersionProvider, isNotNull);
    expect(installedAppVersionQueryProvider, isNotNull);
    expect(SettingsPage, isNotNull);
    expect(DiagnosticModeBanner, isNotNull);
    expect(settingsProvider, isNotNull);
  });

  test('readingPreferencesRecordOf projects 持久化原语只有 String/int', () {
    final ReadingPreferencesRecord record = readingPreferencesRecordOf(
      AppSetting(),
    );
    expect(record.readingModeId, ReadingPreferenceSchema.defaultReadingModeId);
    expect(record.zoomModeId, ReadingPreferenceSchema.defaultZoomModeId);
    expect(
      record.pageReadingDirectionId,
      ReadingPreferenceSchema.defaultPageReadingDirectionId,
    );
    expect(
      record.autoPlayModeId,
      ReadingPreferenceSchema.defaultAutoPlayModeId,
    );
    expect(
      record.webtoonSideMarginPercent,
      ReadingPreferenceSchema.defaultWebtoonSideMarginPercent,
    );
    expect(
      record.webtoonPageGapEnabled,
      ReadingPreferenceSchema.defaultWebtoonPageGapEnabled,
    );
  });
}
