import 'package:flutter/widgets.dart';
import 'package:eromi/shared/application/errors/app_exception.dart';
import 'package:eromi/design-system/design_system.dart';

void showErrorSnackbar(BuildContext context, Object error) {
  final String message = error is AppException
      ? error.message
      : error.toString();
  showAppSnackbar(context, message: message);
}
