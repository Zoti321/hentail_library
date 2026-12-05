import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_ui/material_ui.dart'
    as material_ui
    show
        DefaultMaterialLocalizations,
        GlobalMaterialLocalizations,
        MaterialLocalizations;

export 'package:material_ui/material_ui.dart' show MaterialLocalizations;

/// ## MD3E 自研 UI 与 material_ui
///
/// 新写的 MD3E 输入 / 日历 / 与 M3E 包同屏的自研控件，**文案与 Material 本地化统一走 material_ui**
/// [MaterialLocalizations]（经 [materialLocalizationsOf]），不要再用 Flutter
/// `package:flutter/material.dart` 里的 [MaterialLocalizations]。
///
/// **作用域**
/// - 日历整棵子树：根节点包 [MaterialUiLocalizationsScope]（`en` + material_ui delegate）。
/// - Overlay / Lab 对话框 / 应用根： [materialLocalizationsDelegates]（material_ui
///   Global + Flutter Material，供 M3E 选区菜单与 legacy 控件）。
///
/// material_ui [DefaultMaterialLocalizations] 仅 `en`；[material_ui.GlobalMaterialLocalizations]
/// 覆盖含 `zh` 在内的多语种（M3ETextField 右键菜单依赖此类）。
List<LocalizationsDelegate<dynamic>> get materialLocalizationsDelegates =>
    <LocalizationsDelegate<dynamic>>[
      material_ui.GlobalMaterialLocalizations.delegate,
      material_ui.DefaultMaterialLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ];

/// material_ui [MaterialLocalizations.of]；调用方须在 [MaterialUiLocalizationsScope] 或
/// 已注册 material_ui MaterialLocalizations delegate 的子树内。
material_ui.MaterialLocalizations materialLocalizationsOf(
  BuildContext context,
) {
  return material_ui.MaterialLocalizations.of(context);
}

/// 日历 / M3E 日期控件子树（整表包一层，勿包整弹窗）。
class MaterialUiLocalizationsScope extends StatelessWidget {
  const MaterialUiLocalizationsScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Localizations(
      locale: const Locale('en'),
      delegates: const <LocalizationsDelegate<dynamic>>[
        material_ui.DefaultMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      child: child,
    );
  }
}
