import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ImageSetGatesSettingBuilder = Widget Function(String libraryId);

/// 图集库编辑表单里的资源变更开关。
///
/// 默认不渲染。composition 注入 image_set_library 的设置控件，
/// 避免 library_admin 反向依赖 image_set_library。
final Provider<ImageSetGatesSettingBuilder?>
imageSetGatesSettingBuilderProvider = Provider<ImageSetGatesSettingBuilder?>(
  (Ref ref) => null,
);
