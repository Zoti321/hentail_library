import 'package:eromi/features/reading_stats/domain/reading_activity_stats_repository.dart';
import 'package:eromi/features/reading_stats/domain/record_read_session_activity_command.dart';

/// Persists already-qualified foreground timing facts supplied by Reader.
class RecordReadSessionActivity {
  const RecordReadSessionActivity(this._repository);

  final ReadingActivityStatsRepository _repository;

  Future<void> record({required List<ReadingDurationSegment> segments}) {
    final positive = segments
        .where((segment) => segment.duration > Duration.zero)
        .toList();
    if (positive.isEmpty) return Future<void>.value();
    return _repository.recordSessionActivity(segments: positive);
  }
}
