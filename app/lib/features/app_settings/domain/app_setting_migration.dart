import 'package:hentai_library/features/app_settings/domain/app_setting_defaults.dart';
import 'package:hentai_library/features/app_settings/domain/reading_preferences_schema.dart';

/// Normalizes legacy `settings.json` / aggregate JSON into [AppSetting] shape.
///
/// 阅读偏好字段只做**纯字符串规范化**（ADR-0046）：本模块不认识阅读枚举，
/// 未知 id 原样保留，由 `reader` 的防腐层退回默认值并上报。
Map<String, dynamic> migrateAppSettingJson(Map<String, dynamic> json) {
  final Map<String, dynamic> migrated = Map<String, dynamic>.from(json);

  if (!migrated.containsKey('readingMode') &&
      migrated.containsKey('readerIsVertical')) {
    migrated['readingMode'] = migrated['readerIsVertical'] == true
        ? ReadingPreferenceSchema.readingModeWebtoonId
        : ReadingPreferenceSchema.defaultReadingModeId;
  }
  migrated['readingMode'] = ReadingPreferenceSchema.normalizeReadingModeId(
    migrated['readingMode'],
  );
  // Legacy key `webtoonZoomMode` → `zoomMode`.
  if (!migrated.containsKey('zoomMode') &&
      migrated.containsKey('webtoonZoomMode')) {
    migrated['zoomMode'] = migrated['webtoonZoomMode'];
  }
  migrated['zoomMode'] = ReadingPreferenceSchema.normalizeZoomModeId(
    migrated['zoomMode'],
  );
  migrated['pageReadingDirection'] =
      ReadingPreferenceSchema.normalizePageReadingDirectionId(
        migrated['pageReadingDirection'],
      );
  migrated['autoPlayMode'] = ReadingPreferenceSchema.normalizeAutoPlayModeId(
    migrated['autoPlayMode'],
  );

  if (migrated['autoScrollSecondsPerScreen'] is! int) {
    migrated.remove('autoScrollSecondsPerScreen');
  }

  migrated.remove('readerIsVertical');
  migrated.remove('readerDimLevel');
  migrated.remove('readerAutoPlayEnabled');
  migrated.remove('autoScan');
  migrated.remove('enabledFormatGroups');
  migrated.remove('libraryCatalogSortFlipEnabled');
  // Legacy key `webtoonMarginPercent` → `webtoonSideMarginPercent` (clamp 0–25).
  if (!migrated.containsKey('webtoonSideMarginPercent') &&
      migrated.containsKey('webtoonMarginPercent')) {
    final Object? raw = migrated['webtoonMarginPercent'];
    if (raw is int) {
      migrated['webtoonSideMarginPercent'] =
          ReadingPreferenceSchema.clampWebtoonSideMarginPercent(raw);
    } else if (raw is num) {
      migrated['webtoonSideMarginPercent'] =
          ReadingPreferenceSchema.clampWebtoonSideMarginPercent(raw.toInt());
    }
  }
  migrated.remove('webtoonMarginPercent');
  migrated.remove('webtoonZoomMode');
  migrated.putIfAbsent(
    'useDynamicColor',
    () => AppSettingDefaults.useDynamicColor,
  );
  migrated.putIfAbsent(
    'colorSchemePreference',
    () => AppSettingDefaults.colorSchemePreferenceJsonId,
  );
  migrated.putIfAbsent(
    'fontPreference',
    () => AppSettingDefaults.fontPreferenceJsonId,
  );
  // Browse shell prefs moved to library_browse (ADR-0081); strip if present.
  migrated.remove('preferLibraryRootSeries');
  migrated.remove('defaultLibraryDisplayTarget');
  // Catalog-adjacent prefs moved to owners (ADR-0082); strip if present.
  // healthyMode was retired by ADR-0086 / #518 — strip residual aggregate field.
  migrated.remove('smartFacetMatchEnabled');
  migrated.remove('healthyMode');
  migrated.remove('libraryResourceProbeHintsEnabled');
  // 设置项仅保留 miSans / notoSans；旧 SC/JP 选项并入 Noto Sans。
  final Object? rawFont = migrated['fontPreference'];
  if (rawFont == 'notoSansSc' || rawFont == 'notoSansJp') {
    migrated['fontPreference'] = AppSettingDefaults.fontPreferenceJsonId;
  }
  if (migrated['version'] is int &&
      (migrated['version'] as int) < AppSettingDefaults.schemaVersion) {
    migrated['version'] = AppSettingDefaults.schemaVersion;
  }
  return migrated;
}

/// Reads legacy app-global format groups before they are dropped from AppSetting.
({Object? enabledFormatGroups}) legacyResourceFormatPayloadFromJson(
  Map<String, dynamic> json,
) => (enabledFormatGroups: json['enabledFormatGroups']);

/// Reads legacy app-level autoScan before it is dropped from AppSetting.
bool? legacyAutoScanFromJson(Map<String, dynamic> json) {
  final Object? raw = json['autoScan'];
  if (raw is bool) {
    return raw;
  }
  return null;
}
