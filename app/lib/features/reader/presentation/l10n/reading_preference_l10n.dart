import 'package:hentai_library/l10n/app_localizations.dart';

import 'package:hentai_library/features/reader/domain/auto_play_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';

/// 阅读偏好枚举在 UI 中的本地化文案（由 read_session 拥有，避免 core→feature 依赖）。
extension ReadingPreferenceL10n on AppLocalizations {
  String readerModeCategoryLabel(ReaderModeCategory category) {
    return switch (category) {
      ReaderModeCategory.paged => readingModeCategoryPaged,
      ReaderModeCategory.webtoon => readingModeCategoryWebtoon,
    };
  }

  String autoPlayModeLabel(AutoPlayMode mode) {
    return switch (mode) {
      AutoPlayMode.comicOnce => autoPlayModeComicOnce,
      AutoPlayMode.comicLoop => autoPlayModeComicLoop,
      AutoPlayMode.seriesOnce => autoPlayModeSeriesOnce,
      AutoPlayMode.seriesLoop => autoPlayModeSeriesLoop,
    };
  }

  String pagedLayoutLabel(PagedLayout layout) {
    return switch (layout) {
      PagedLayout.single => readingModePagedSingle,
      PagedLayout.dual => readingModePagedDual,
    };
  }

  String readerZoomModeLabel(ReaderZoomMode mode) {
    return switch (mode) {
      ReaderZoomMode.fitScreen => readerZoomFitScreen,
      ReaderZoomMode.fitWidth => readerZoomFitWidth,
      ReaderZoomMode.fitHeight => readerZoomFitHeight,
      ReaderZoomMode.smartFill => readerZoomSmartFill,
      ReaderZoomMode.originalSize => readerZoomOriginalSize,
    };
  }

  String pageReadingDirectionLabel(PageReadingDirection direction) {
    return switch (direction) {
      PageReadingDirection.leftToRight => pageReadingDirectionLtr,
      PageReadingDirection.rightToLeft => pageReadingDirectionRtl,
    };
  }

  String readingModeLabel(ReadingMode mode) {
    return switch (mode) {
      ReadingMode.paged => readingModePaged,
      ReadingMode.webtoon => readingModeWebtoon,
      ReadingMode.dualPage => readingModeDualPage,
    };
  }
}
