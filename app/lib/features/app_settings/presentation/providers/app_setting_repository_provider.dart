import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/app_settings/domain/app_setting_repository.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<AppSettingRepository> appSettingRepositoryProvider =
    requiredProvider('appSettingRepositoryProvider');
