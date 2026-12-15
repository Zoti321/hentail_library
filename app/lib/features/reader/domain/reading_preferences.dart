import 'package:hentai_library/features/app_settings/public/reading_preferences_schema.dart';

import 'auto_play_interval.dart';
import 'auto_play_mode.dart';
import 'reading_mode.dart';

/// L2 领域值对象：阅读偏好的语义形态（枚举字段）。
///
/// 由 `reader/public/reading_preferences_acl.dart` 从持久化原语记录解码而来；
/// `app_settings` 永远看不到本类型（ADR-0046）。
class ReadingPreferences {
  const ReadingPreferences({
    required this.readingMode,
    required this.zoomMode,
    required this.pageReadingDirection,
    required this.autoPlayMode,
    required this.autoPlayIntervalSeconds,
    required this.autoScrollSecondsPerScreen,
    required this.webtoonSideMarginPercent,
    required this.webtoonPageGapEnabled,
  });

  /// 全默认值（`app_settings` 尚未加载时的兜底）。
  const ReadingPreferences.defaults()
    : readingMode = kDefaultReadingMode,
      zoomMode = kDefaultReaderZoomMode,
      pageReadingDirection = kDefaultPageReadingDirection,
      autoPlayMode = kDefaultAutoPlayMode,
      autoPlayIntervalSeconds = kReaderAutoPlayIntervalDefault,
      autoScrollSecondsPerScreen =
          ReadingPreferenceSchema.defaultAutoScrollSecondsPerScreen,
      webtoonSideMarginPercent =
          ReadingPreferenceSchema.defaultWebtoonSideMarginPercent,
      webtoonPageGapEnabled =
          ReadingPreferenceSchema.defaultWebtoonPageGapEnabled;

  final ReadingMode readingMode;
  final ReaderZoomMode zoomMode;
  final PageReadingDirection pageReadingDirection;
  final AutoPlayMode autoPlayMode;
  final int autoPlayIntervalSeconds;
  final int autoScrollSecondsPerScreen;
  final int webtoonSideMarginPercent;
  final bool webtoonPageGapEnabled;

  ReadingPreferences copyWith({
    ReadingMode? readingMode,
    ReaderZoomMode? zoomMode,
    PageReadingDirection? pageReadingDirection,
    AutoPlayMode? autoPlayMode,
    int? autoPlayIntervalSeconds,
    int? autoScrollSecondsPerScreen,
    int? webtoonSideMarginPercent,
    bool? webtoonPageGapEnabled,
  }) {
    return ReadingPreferences(
      readingMode: readingMode ?? this.readingMode,
      zoomMode: zoomMode ?? this.zoomMode,
      pageReadingDirection: pageReadingDirection ?? this.pageReadingDirection,
      autoPlayMode: autoPlayMode ?? this.autoPlayMode,
      autoPlayIntervalSeconds:
          autoPlayIntervalSeconds ?? this.autoPlayIntervalSeconds,
      autoScrollSecondsPerScreen:
          autoScrollSecondsPerScreen ?? this.autoScrollSecondsPerScreen,
      webtoonSideMarginPercent:
          webtoonSideMarginPercent ?? this.webtoonSideMarginPercent,
      webtoonPageGapEnabled:
          webtoonPageGapEnabled ?? this.webtoonPageGapEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ReadingPreferences &&
        other.readingMode == readingMode &&
        other.zoomMode == zoomMode &&
        other.pageReadingDirection == pageReadingDirection &&
        other.autoPlayMode == autoPlayMode &&
        other.autoPlayIntervalSeconds == autoPlayIntervalSeconds &&
        other.autoScrollSecondsPerScreen == autoScrollSecondsPerScreen &&
        other.webtoonSideMarginPercent == webtoonSideMarginPercent &&
        other.webtoonPageGapEnabled == webtoonPageGapEnabled;
  }

  @override
  int get hashCode => Object.hash(
    readingMode,
    zoomMode,
    pageReadingDirection,
    autoPlayMode,
    autoPlayIntervalSeconds,
    autoScrollSecondsPerScreen,
    webtoonSideMarginPercent,
    webtoonPageGapEnabled,
  );

  @override
  String toString() =>
      'ReadingPreferences(readingMode: $readingMode, '
      'zoomMode: $zoomMode, '
      'pageReadingDirection: $pageReadingDirection, '
      'autoPlayMode: $autoPlayMode, '
      'autoPlayIntervalSeconds: $autoPlayIntervalSeconds, '
      'autoScrollSecondsPerScreen: $autoScrollSecondsPerScreen, '
      'webtoonSideMarginPercent: $webtoonSideMarginPercent, '
      'webtoonPageGapEnabled: $webtoonPageGapEnabled)';
}
