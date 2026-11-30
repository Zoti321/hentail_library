import 'package:flutter/widgets.dart';

import 'lab_dialog_route.dart';
import '../../layout/breakpoints.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// Lab 对话框统一入口（M3EDialog；断点与 [Breakpoints.expanded] 对齐）。
///
/// 默认 [useRootNavigator]：scrim 覆盖整窗（含导航轨），与 [M3EDialog.show] 一致。
/// Widgetbook / 嵌套预览传 `false`。
abstract final class LabDialogPresenter {
  static bool usesFullScreenPresentation(BuildContext context) {
    return windowSizeClassOf(context).usesMetadataEditFullScreenRoute;
  }

  static Future<T?> showBasic<T>(
    BuildContext context, {
    required Widget dialog,
    bool barrierDismissible = true,
    M3EDialogPosition position = M3EDialogPosition.center,
    bool useRootNavigator = true,
  }) {
    return pushLabDialogRoute<T>(
      context,
      variant: M3EDialogVariant.basic,
      barrierDismissible: barrierDismissible,
      useRootNavigator: useRootNavigator,
      builder: (BuildContext routeContext) {
        return M3EScrimSystemUi.wrap(
          M3EDialogInset(
            padding: M3ETheme.of(routeContext).dialogTheme.screenMargin,
            alignment: position.alignment,
            child: dialog,
          ),
        );
      },
    );
  }

  static Future<T?> showFullScreen<T>(
    BuildContext context, {
    required String title,
    required Widget body,
    String? confirmLabel,
    VoidCallback? onConfirm,
    List<Widget> bottomActions = const <Widget>[],
    bool useRootNavigator = true,
  }) {
    return pushLabDialogRoute<T>(
      context,
      variant: M3EDialogVariant.fullScreen,
      barrierDismissible: false,
      useRootNavigator: useRootNavigator,
      builder: (_) {
        return M3EFullScreenDialog(
          title: title,
          body: body,
          confirmLabel: confirmLabel,
          onConfirm: onConfirm,
          bottomActions: bottomActions,
        );
      },
    );
  }
}
