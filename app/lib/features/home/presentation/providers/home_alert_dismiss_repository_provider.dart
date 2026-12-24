import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/home/domain/home_alert_dismiss_repository.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<HomeAlertDismissRepository> homeAlertDismissRepositoryProvider =
    requiredProvider('homeAlertDismissRepositoryProvider');
