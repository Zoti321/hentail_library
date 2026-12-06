import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 首页媒体 shortcut 卡填色（MD3 *Container，与全库统计 bento 同系）。
abstract final class HomeShortcutCardColors {
  static Color mediaBackground(M3EColorScheme scheme) =>
      scheme.primaryContainer;

  static Color mediaForeground(M3EColorScheme scheme) =>
      scheme.onPrimaryContainer;
}
