import 'package:eromi/shared/application/errors/app_exception.dart';

String appErrorMessage(Object error) =>
    error is AppException ? error.message : error.toString();
