import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/reading_history/domain/reading_progress_commands.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

final Provider<RecordReadingProgressCommand>
recordReadingProgressCommandProvider = requiredProvider(
  'recordReadingProgressCommandProvider',
);
final Provider<ReadResumePageQuery> readResumePageQueryProvider =
    requiredProvider('readResumePageQueryProvider');
