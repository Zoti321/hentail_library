import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../layout/breakpoints.dart';
import '../overlays/overlay_route_scope.dart';

const Duration kAppSnackbarDefaultDuration = Duration(seconds: 3);
const double kAppSnackbarMaxWidth = 560;
const double kAppSnackbarInset = 16;

/// 统一经 [M3ESnackbar] 呈现的轻量反馈（生产路由均使用此入口，勿再使用 overlay Toast）。
void showAppSnackbar(
  BuildContext context, {
  required String message,
  Duration duration = kAppSnackbarDefaultDuration,
}) {
  if (!context.mounted) {
    return;
  }
  final scope = OverlayRouteScopeSnapshot.capture(context);
  final messenger = ScaffoldMessenger.of(context);
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      clipBehavior: Clip.none,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.all(kAppSnackbarInset),
      hitTestBehavior: HitTestBehavior.deferToChild,
      content: OverlayRouteScope(
        scope: scope,
        child: AppSnackbarContent(message: message),
      ),
    ),
  );
}

/// M3E surface with content-sized width on expanded windows.
class AppSnackbarContent extends StatelessWidget {
  const AppSnackbarContent({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final bool expanded = windowSizeClassOf(context).isAtLeastExpanded;
    final theme = M3ETheme.of(context);
    final snackTheme = theme.snackBarTheme;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxWidth = constraints.maxWidth.clamp(
          0,
          expanded ? kAppSnackbarMaxWidth : snackTheme.maxWidth,
        );
        double width = maxWidth;
        if (expanded) {
          final painter = TextPainter(
            text: TextSpan(
              text: message,
              style: snackTheme.messageStyle(
                theme.typeScale,
                theme.colorScheme,
              ),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.maybeLocaleOf(context),
          )..layout();
          width =
              (painter.maxIntrinsicWidth +
                      snackTheme.startPadding +
                      snackTheme.endPadding)
                  .ceilToDouble()
                  .clamp(0, maxWidth);
          painter.dispose();
        }
        return Align(
          alignment: expanded ? Alignment.bottomLeft : Alignment.bottomCenter,
          heightFactor: 1,
          child: SizedBox(
            width: width,
            child: M3ESnackbar(message: message),
          ),
        );
      },
    );
  }
}

void showSuccessSnackbar(BuildContext context, String message) {
  showAppSnackbar(context, message: message);
}

void showInfoSnackbar(BuildContext context, String message) {
  showAppSnackbar(context, message: message);
}
