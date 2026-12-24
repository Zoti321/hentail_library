import 'package:eromi/composition/modules/reading_history/reading_progress_commands.dart';
import 'package:eromi/composition/modules/reading_history/reading_progress_stream.dart';
import 'package:eromi/features/reading_history/public.dart';
import 'package:eromi/shared/presentation/providers/reading_history_providers.dart';
import 'package:riverpod/misc.dart' show Override;

List<Override> readingHistorySharedStateOverrides() => <Override>[
  recordReadingProgressCommandProvider.overrideWith(
    createRecordReadingProgressCommand,
  ),
  readResumePageQueryProvider.overrideWith(createReadResumePageQuery),
  readingHistoryProgressProvider.overrideWith(
    createReadingHistoryProgressStream,
  ),
];
