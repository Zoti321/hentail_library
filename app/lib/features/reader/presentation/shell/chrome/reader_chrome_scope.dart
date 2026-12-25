import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 沉浸阅读色彩（MD3 tonal surface + 纯黑 letterbox；Lab 暂不接封面 Monet）。
abstract final class ReaderImmersiveColors {
  /// 画格外 letterbox：深黑底，突出纸面与 M3E 控件对比。
  static Color letterbox(M3EColorScheme scheme) => const Color(0xFF121212);

  /// Neutral, nearly opaque chrome keeps text readable over arbitrary pages.
  static Color chromeSurface(M3EColorScheme scheme) =>
      scheme.surfaceContainer.withValues(alpha: 0.98);

  static Color onChrome(M3EColorScheme scheme) => scheme.onSurface;

  static Color onChromeVariant(M3EColorScheme scheme) =>
      scheme.onSurfaceVariant;

  /// 底部浮动面板顶圆角（M3 shape extra-large 量级）。
  static const double bottomChromeTopRadius = 28;
}

/// 沉浸阅读 chrome 上的前景色（继承 M3E [ColorScheme]）。
class ReaderChromeScope extends InheritedWidget {
  const ReaderChromeScope({
    super.key,
    required this.onChrome,
    required this.onChromeVariant,
    required super.child,
  });

  final Color onChrome;
  final Color onChromeVariant;

  static ReaderChromeScope of(BuildContext context) {
    final ReaderChromeScope? scope = context
        .dependOnInheritedWidgetOfExactType<ReaderChromeScope>();
    assert(scope != null, 'ReaderChromeScope not found');
    return scope!;
  }

  static ReaderChromeScope? maybeOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<ReaderChromeScope>();
  }

  @override
  bool updateShouldNotify(ReaderChromeScope oldWidget) {
    return onChrome != oldWidget.onChrome ||
        onChromeVariant != oldWidget.onChromeVariant;
  }
}
