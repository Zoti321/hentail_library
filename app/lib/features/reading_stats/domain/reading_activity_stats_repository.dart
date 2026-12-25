import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';
import 'package:eromi/features/reading_stats/domain/record_read_session_activity_command.dart';

/// Reading activity stats 仓储（owner：`reading_stats`）。
abstract class ReadingActivityStatsRepository {
  Stream<ReadingActivityStats> watchActivityStats();

  Future<void> recordSessionActivity({
    required List<ReadingDurationSegment> segments,
  });

  Future<void> refreshDate();
}
