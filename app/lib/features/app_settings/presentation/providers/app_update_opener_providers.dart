import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/app_settings/application/app_update_opener.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<AppUpdateOpener> openDownloadedUpdateProvider = requiredProvider(
  'openDownloadedUpdateProvider',
);

final Provider<AppUpdateOpener> openReleasePageProvider = requiredProvider(
  'openReleasePageProvider',
);
