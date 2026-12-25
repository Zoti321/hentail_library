import 'package:eromi/features/reader/application/manage_read_session_use_case.dart';
import 'package:eromi/features/reader/application/open_read_session_use_case.dart';
import 'package:eromi/features/reader/domain/read_session_capabilities.dart';
import 'package:eromi/features/reader/domain/read_session_source.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/features/reading_stats/application/record_read_session_activity.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats_repository.dart';
import 'package:eromi/features/reading_stats/domain/record_read_session_activity_command.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:test/test.dart';

class _NoReaderIo implements OpenReadSessionUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected reader I/O');
}

class _DurationStore implements ReadingActivityStatsRepository {
  final Map<String, Duration> days = {};
  Duration get total =>
      days.values.fold(Duration.zero, (sum, duration) => sum + duration);

  @override
  Stream<ReadingActivityStats> watchActivityStats() => const Stream.empty();

  @override
  Future<void> refreshDate() async {}

  @override
  Future<void> recordSessionActivity({
    required List<ReadingDurationSegment> segments,
  }) async {
    for (final segment in segments) {
      days.update(
        segment.localDate,
        (value) => value + segment.duration,
        ifAbsent: () => segment.duration,
      );
    }
  }
}

void main() {
  late Duration monotonic;
  late DateTime wall;
  late _DurationStore store;
  late ManageReadSessionUseCase reader;
  final capabilities = ReadSessionCapabilities.from(
    ComicReadSessionSource('c1'),
  );
  const comic = ReaderComicRef(
    comicId: 'c1',
    path: '/comic',
    resourceType: ResourceType.zip,
    title: 'Comic',
    pageCount: 10,
  );

  setUp(() {
    monotonic = Duration.zero;
    wall = DateTime(2026, 12, 24, 12);
    store = _DurationStore();
    reader = ManageReadSessionUseCase(
      openReadSession: _NoReaderIo(),
      now: () => wall,
      elapsedNow: () => monotonic,
      recordProgress: ({
        required comicId,
        required title,
        required lastReadTime,
        required pageIndex,
      }) async {},
      recordActivity: RecordReadSessionActivity(store).record,
    );
  });

  void advance(Duration duration) {
    monotonic += duration;
    wall = wall.add(duration);
  }

  Future<void> begin() =>
      reader.beginReadSession(capabilities: capabilities, comic: comic);

  test('one session qualifies across pauses and counts later short fragments exactly once', () async {
    await begin();
    advance(const Duration(seconds: 6));
    await reader.pauseForeground();
    expect(store.total, Duration.zero);
    advance(const Duration(seconds: 30));
    reader.resumeForeground();
    advance(const Duration(seconds: 6));
    await reader.pauseForeground();
    expect(store.total, const Duration(seconds: 12));
    reader.resumeForeground();
    advance(const Duration(seconds: 3));
    await reader.pauseForeground();
    await reader.pauseForeground();
    await reader.endSession();
    expect(store.total, const Duration(seconds: 15));
  });

  test(
    'independent six second opens never qualify, including the last page',
    () async {
      for (var i = 0; i < 2; i++) {
        await begin();
        reader.updatePage(10);
        advance(const Duration(seconds: 6));
        await reader.endSession();
      }
      expect(store.total, Duration.zero);
    },
  );

  test(
    'midnight splits the full qualifying session between actual local dates',
    () async {
      wall = DateTime(2026, 12, 24, 23, 59, 54);
      await begin();
      advance(const Duration(seconds: 12));
      await reader.endSession();
      expect(store.total, const Duration(seconds: 12));
      expect(store.days['2026-12-24'], const Duration(seconds: 6));
      expect(store.days['2026-12-25'], const Duration(seconds: 6));
    },
  );

  test(
    '9.999 seconds is discarded and exactly ten seconds counts in full',
    () async {
      await begin();
      advance(const Duration(milliseconds: 9999));
      await reader.endSession();
      expect(store.total, Duration.zero);
      await begin();
      advance(const Duration(seconds: 10));
      await reader.endSession();
      expect(store.total, const Duration(seconds: 10));
    },
  );

  test('wall clock changes cannot create reading time', () async {
    await begin();
    monotonic += const Duration(seconds: 12);
    wall = wall.add(const Duration(days: 7));
    await reader.endSession();
    expect(store.total, const Duration(seconds: 12));
  });
}
