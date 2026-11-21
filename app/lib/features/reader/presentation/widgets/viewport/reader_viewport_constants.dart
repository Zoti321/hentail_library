const Duration kReaderPageCrossfadeDuration = Duration(milliseconds: 150);

const Duration kReaderPageTurnAnimationDuration = kReaderPageCrossfadeDuration;

/// 条漫连续列表内容区逻辑宽度（全视口宽）。
double readerContinuousSlotLogicalWidth(double viewportWidth) => viewportWidth;

/// 单页翻页模式下单页占满视口宽度。
double readerPagedSlotLogicalWidth(double viewportWidth) => viewportWidth;

/// 双页模式下单侧页槽逻辑宽度。
double readerDualPageSlotLogicalWidth(double viewportWidth) =>
    viewportWidth / 2;
