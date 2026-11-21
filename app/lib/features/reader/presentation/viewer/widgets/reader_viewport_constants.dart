import 'package:hentai_library/features/app_settings/public/reading_preferences_schema.dart';

const Duration kReaderPageCrossfadeDuration = Duration(milliseconds: 150);

const Duration kReaderPageTurnAnimationDuration = kReaderPageCrossfadeDuration;

/// 条漫页间空隙高度（开启「页间空隙」时）。
const double kReaderWebtoonPageGap = 8;

/// Scroll layout 在侧边留白下的内容区逻辑宽度。
///
/// [marginPercent] 为两侧合计占视口宽度的百分比（0–25）。
double readerContinuousSlotLogicalWidth(
  double viewportWidth, {
  int marginPercent = ReadingPreferenceSchema.defaultWebtoonSideMarginPercent,
}) {
  final int normalized = ReadingPreferenceSchema.clampWebtoonSideMarginPercent(
    marginPercent,
  );
  return viewportWidth * (1 - normalized / 100);
}

/// 单页翻页模式下单页占满视口宽度。
double readerPagedSlotLogicalWidth(double viewportWidth) => viewportWidth;

/// 双页模式下单侧页槽逻辑宽度。
double readerDualPageSlotLogicalWidth(double viewportWidth) =>
    viewportWidth / 2;
