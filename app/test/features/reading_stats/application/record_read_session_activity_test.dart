import 'package:test/test.dart';
import 'package:eromi/features/reading_stats/application/record_read_session_activity.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats_repository.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';
import 'package:eromi/features/reading_stats/domain/record_read_session_activity_command.dart';

void main() {
  test('only positive qualified timing facts reach persistence', () async {
    final repo = _DurationRepository();
    final useCase = RecordReadSessionActivity(repo);
    await useCase.record(
      segments: const [
        ReadingDurationSegment(
          localDate: '2026-12-24',
          duration: Duration.zero,
        ),
        ReadingDurationSegment(
          localDate: '2026-12-24',
          duration: Duration(seconds: -1),
        ),
      ],
    );
    expect(repo.total, Duration.zero);
    await useCase.record(
      segments: const [
        ReadingDurationSegment(
          localDate: '2026-12-24',
          duration: Duration(seconds: 3),
        ),
      ],
    );
    expect(repo.total, const Duration(seconds: 3));
  });
}

final class _DurationRepository implements ReadingActivityStatsRepository {
  Duration total = Duration.zero;
  @override
  Stream<ReadingActivityStats> watchActivityStats() => const Stream.empty();
  @override
  Future<void> refreshDate() async {}
  @override
  Future<void> recordSessionActivity({
    required List<ReadingDurationSegment> segments,
  }) async {
    for (final segment in segments) {
      total += segment.duration;
    }
  }
}
