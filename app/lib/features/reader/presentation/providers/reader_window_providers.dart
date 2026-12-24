import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<Future<void> Function(bool)>
readerWindowFullscreenCommandProvider = requiredProvider(
  'readerWindowFullscreenCommandProvider',
);
