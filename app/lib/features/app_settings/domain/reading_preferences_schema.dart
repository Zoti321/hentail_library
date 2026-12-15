/// 阅读偏好**持久化 schema**（ADR-0046）：id 白名单、默认值与归一化常量。
///
/// 本文件只认识 `String` / `int` 原语，不认识任何阅读枚举——阅读语义归 `reader`。
/// `reader` 侧防腐层（`features/reader/public/reading_preferences_acl.dart`）
/// 把这些 id 映射回领域枚举；两侧 id 集合与默认值由
/// `test/architecture/reading_preferences_acl_shape_test.dart` 锁定一致。
library;

/// L1 传输记录：字段全部为持久化原语。
///
/// 这是 `app_settings` 唯一跨模块的阅读偏好出口（ADR-0040 允许的 `typedef` 投影）。
typedef ReadingPreferencesRecord = ({
  String readingModeId,
  String zoomModeId,
  String pageReadingDirectionId,
  String autoPlayModeId,
  int autoPlayIntervalSeconds,
  int autoScrollSecondsPerScreen,
  int webtoonSideMarginPercent,
  bool webtoonPageGapEnabled,
});

/// 阅读偏好落盘键与值域（`app_setting_json` 扁平字段，`version` 不变）。
abstract final class ReadingPreferenceSchema {
  ReadingPreferenceSchema._();

  // ---- 阅读模式 ----
  static const String readingModePagedId = 'paged';
  static const String readingModeWebtoonId = 'webtoon';
  static const String readingModeDualPageId = 'dualPage';
  static const String defaultReadingModeId = readingModePagedId;
  static const Set<String> readingModeIds = <String>{
    readingModePagedId,
    readingModeWebtoonId,
    readingModeDualPageId,
  };

  /// 旧版阅读模式字符串 → 现行 id（其余字符串原样保留，交由 ACL 兜底上报）。
  static const Map<String, String> legacyReadingModeIds = <String, String>{
    'continuousVertical': readingModeWebtoonId,
    'dualPageNoCover': readingModeDualPageId,
  };

  // ---- 缩放模式（翻页 / 条漫共用）----
  static const String zoomFitScreenId = 'fitScreen';
  static const String zoomFitWidthId = 'fitWidth';
  static const String zoomFitHeightId = 'fitHeight';
  static const String zoomSmartFillId = 'smartFill';
  static const String zoomOriginalSizeId = 'originalSize';
  static const String defaultZoomModeId = zoomFitScreenId;
  static const Set<String> zoomModeIds = <String>{
    zoomFitScreenId,
    zoomFitWidthId,
    zoomFitHeightId,
    zoomSmartFillId,
    zoomOriginalSizeId,
  };

  // ---- 翻页方向 ----
  static const String pageReadingDirectionLtrId = 'ltr';
  static const String pageReadingDirectionRtlId = 'rtl';
  static const String defaultPageReadingDirectionId = pageReadingDirectionLtrId;
  static const Set<String> pageReadingDirectionIds = <String>{
    pageReadingDirectionLtrId,
    pageReadingDirectionRtlId,
  };

  // ---- 自动播放模式 ----
  static const String autoPlayComicOnceId = 'comicOnce';
  static const String autoPlayComicLoopId = 'comicLoop';
  static const String autoPlaySeriesOnceId = 'seriesOnce';
  static const String autoPlaySeriesLoopId = 'seriesLoop';
  static const String defaultAutoPlayModeId = autoPlayComicOnceId;
  static const Set<String> autoPlayModeIds = <String>{
    autoPlayComicOnceId,
    autoPlayComicLoopId,
    autoPlaySeriesOnceId,
    autoPlaySeriesLoopId,
  };

  // ---- 数值字段 ----
  /// 阅读器自动播放间隔（秒）。
  static const int defaultAutoPlayIntervalSeconds = 5;
  static const int minAutoPlayIntervalSeconds = 1;
  static const int maxAutoPlayIntervalSeconds = 60;

  static const int defaultAutoScrollSecondsPerScreen = 10;
  static const int minAutoScrollSecondsPerScreen = 2;
  static const int maxAutoScrollSecondsPerScreen = 60;

  static int clampAutoScrollSecondsPerScreen(int seconds) => seconds.clamp(
    minAutoScrollSecondsPerScreen,
    maxAutoScrollSecondsPerScreen,
  );

  /// 条漫侧边留白：两侧合计占视口宽度百分比。
  static const int defaultWebtoonSideMarginPercent = 0;
  static const int maxWebtoonSideMarginPercent = 25;

  /// 条漫页间空隙（默认关闭）。
  static const bool defaultWebtoonPageGapEnabled = false;

  /// 自动播放间隔归一化：clamp 到 `[min, max]`。
  static int clampAutoPlayIntervalSeconds(int seconds) =>
      seconds.clamp(minAutoPlayIntervalSeconds, maxAutoPlayIntervalSeconds);

  /// 条漫侧边留白归一化：clamp 到 `[0, max]`。
  static int clampWebtoonSideMarginPercent(int value) =>
      value.clamp(0, maxWebtoonSideMarginPercent);

  // ---- 字符串规范化（纯函数，不解析领域枚举）----

  /// 阅读模式 id 规范化：旧别名就地改名；未知/空串原样保留，
  /// 由 `reader` 的 `decode` 退回默认值并上报（不静默掩盖配置损坏）。
  static String normalizeReadingModeId(Object? raw) {
    if (raw is! String) {
      return defaultReadingModeId;
    }
    return legacyReadingModeIds[raw] ?? raw;
  }

  static String normalizeZoomModeId(Object? raw) =>
      raw is String ? raw : defaultZoomModeId;

  static String normalizePageReadingDirectionId(Object? raw) =>
      raw is String ? raw : defaultPageReadingDirectionId;

  static String normalizeAutoPlayModeId(Object? raw) =>
      raw is String ? raw : defaultAutoPlayModeId;
}
