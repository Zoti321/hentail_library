import 'package:json_annotation/json_annotation.dart';

/// 全局阅读模式。
@JsonEnum(alwaysCreate: true)
enum ReadingMode {
  @JsonValue('paged')
  paged,
  @JsonValue('webtoon')
  webtoon,
  @JsonValue('dualPage')
  dualPage,
}

/// 顶栏阅读设置 Dialog 中的一级模式。
enum ReaderModeCategory { paged, webtoon }

/// 翻页模式下的页面布局（二级选项）。
enum PagedLayout { single, dual }

/// 翻页 / 条漫共用缩放模式。
enum ReaderZoomMode {
  fitScreen,
  fitWidth,
  fitHeight,
  smartFill,
  originalSize,
}

const ReaderZoomMode kDefaultReaderZoomMode = ReaderZoomMode.fitScreen;

/// 翻页阅读方向（仅翻页族生效）。
enum PageReadingDirection { leftToRight, rightToLeft }

const PageReadingDirection kDefaultPageReadingDirection =
    PageReadingDirection.leftToRight;

extension PagedLayoutX on PagedLayout {
  ReadingMode toReadingMode() => switch (this) {
    PagedLayout.single => ReadingMode.paged,
    PagedLayout.dual => ReadingMode.dualPage,
  };
}

extension ReadingModeX on ReadingMode {
  bool get isWebtoon => this == ReadingMode.webtoon;

  bool get isPagedFamily => !isWebtoon;

  bool get supportsAutoPlay => !isWebtoon;

  bool get isDualPageMode => this == ReadingMode.dualPage;

  bool get usesSpreadNavigation => isDualPageMode;

  ReaderModeCategory get category =>
      isWebtoon ? ReaderModeCategory.webtoon : ReaderModeCategory.paged;

  PagedLayout? get pagedLayout => switch (this) {
    ReadingMode.paged => PagedLayout.single,
    ReadingMode.dualPage => PagedLayout.dual,
    ReadingMode.webtoon => null,
  };
}

const ReadingMode kDefaultReadingMode = ReadingMode.paged;

ReadingMode readingModeFromJson(Object? json) {
  if (json is String) {
    if (json == 'continuousVertical') {
      return ReadingMode.webtoon;
    }
    // 旧版「双页（封面独立）」并入普通双页。
    if (json == 'dualPageNoCover') {
      return ReadingMode.dualPage;
    }
    for (final MapEntry<ReadingMode, String> entry
        in _$ReadingModeEnumMap.entries) {
      if (entry.value == json) {
        return entry.key;
      }
    }
  }
  return kDefaultReadingMode;
}

String readingModeToJson(ReadingMode mode) => _$ReadingModeEnumMap[mode]!;

const _$ReadingModeEnumMap = {
  ReadingMode.paged: 'paged',
  ReadingMode.webtoon: 'webtoon',
  ReadingMode.dualPage: 'dualPage',
};
