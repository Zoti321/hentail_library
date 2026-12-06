import 'package:hentai_library/design-system/design_system.dart';

/// 作者资料正文最大宽度（资料页信息密度低，窄列更易读）。
const double kAuthorDetailContentMaxWidth = 720;

/// 横幅目标宽高比（宽:高）与高度钳制：随 [WindowSizeClass] 变化。
///
/// 参考 Pixiv 封面约 2:1、X/Twitter 约 3:1；窄屏偏高、宽屏略扁但仍比固定 220 更高。
double authorDetailBannerHeight({
  required double width,
  required WindowSizeClass sizeClass,
}) {
  final double ratio = switch (sizeClass) {
    WindowSizeClass.compact => 2.0,
    WindowSizeClass.medium => 2.25,
    WindowSizeClass.expanded => 2.5,
    WindowSizeClass.large => 2.75,
    WindowSizeClass.extraLarge => 3.0,
  };
  final double minHeight = switch (sizeClass) {
    WindowSizeClass.compact => 220,
    WindowSizeClass.medium => 260,
    WindowSizeClass.expanded => 280,
    WindowSizeClass.large || WindowSizeClass.extraLarge => 300,
  };
  final double maxHeight = switch (sizeClass) {
    WindowSizeClass.compact => 300,
    WindowSizeClass.medium => 340,
    WindowSizeClass.expanded => 380,
    WindowSizeClass.large => 420,
    WindowSizeClass.extraLarge => 460,
  };
  if (width <= 0) {
    return minHeight;
  }
  return (width / ratio).clamp(minHeight, maxHeight);
}
