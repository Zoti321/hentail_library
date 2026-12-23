import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../overlays/overlay_route_scope.dart';
import 'lab_dialog_route.dart';
import '../scaffold/metadata_edit_form_scroll.dart';
import '../../layout/breakpoints.dart';
import '../../layout/metadata_edit_form_metrics.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// 表单类弹窗统一入口：基于 [M3EDialog.showAdaptive]。
///
/// 宽度 < [Breakpoints.expanded]（840）时为全屏，否则为 M3EDialog 基础弹窗；
/// 断点由应用主题 `dialogTheme.compactBreakpoint` 提供（见 `buildAppM3eThemeData`）。
/// [form] 只传表单主体，标题与按钮由弹窗提供；[basicMaxWidth] 为内容区宽度上限。
Future<T?> showAdaptiveFormDialog<T>(
  BuildContext context, {
  required String title,
  required Widget form,
  required String confirmLabel,
  required String dismissLabel,
  required VoidCallback? onConfirm,
  required double basicMaxWidth,
}) {
  final bool fullScreen = windowSizeClassOf(context)
      .usesMetadataEditFullScreenRoute;
  final M3EThemeData theme = M3ETheme.of(context);
  final double contentWidth = math.min(
    basicMaxWidth,
    MetadataEditFormMetrics.dialogContentMaxWidth(context),
  );
  final double contentHeight = MetadataEditFormMetrics.dialogContentMaxHeight(
    context,
  );
  // 表单主体由 ComicMetadataEditForm 自行分区滚动，避免对话框双层滚动与滚动条。
  final Widget material = Material(
    type: MaterialType.transparency,
    child: ScrollConfiguration(
      behavior: MetadataEditScrollBehavior(),
      child: SizedBox(
        height: contentHeight,
        width: double.infinity,
        child: form,
      ),
    ),
  );
  final Widget content = fullScreen
      ? material
      : ConstrainedBox(
          constraints: BoxConstraints(maxWidth: contentWidth),
          child: material,
        );
  final M3EThemeData themed = theme.copyWith(
    dialogTheme: theme.dialogTheme.copyWith(
      maxWidth: contentWidth + theme.dialogTheme.padding.horizontal,
    ),
  );
  final OverlayRouteScopeSnapshot scope = OverlayRouteScopeSnapshot.capture(
    context,
  );
  final OverlayRouteScopeSnapshot scopedTheme = scope.withM3e(themed);

  if (fullScreen) {
    return pushLabDialogRoute<T>(
      context,
      variant: M3EDialogVariant.fullScreen,
      barrierDismissible: false,
      builder: (_) => OverlayRouteScope(
        scope: scopedTheme,
        child: Material(
          type: MaterialType.transparency,
          child: M3EFullScreenDialog(
            title: title,
            body: content,
            confirmLabel: confirmLabel,
            onConfirm: onConfirm,
          ),
        ),
      ),
    );
  }

  return M3EDialog.show<T>(
    context,
    dialog: OverlayRouteScope(
      scope: scopedTheme,
      child: M3EAdaptiveDialog(
        title: title,
        content: content,
        confirmLabel: confirmLabel,
        onConfirm: onConfirm,
        dismissLabel: dismissLabel,
      ),
    ),
  );
}
