import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/home/domain/home_probe_preferences_repository.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<HomeProbePreferencesRepository>
homeProbePreferencesRepositoryProvider = requiredProvider(
  'homeProbePreferencesRepositoryProvider',
);
