import 'package:fake_async/fake_async.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';
import 'package:eromi/features/reading_stats/infrastructure/repositories/reading_activity_stats_repository_impl.dart';
import 'package:eromi/src/rust/api/reading_activity.dart';
import 'package:eromi/src/rust/frb_generated.dart';

// The external native boundary is simulated; repository lifecycle is real.
class _StatsApi implements RustLibApi {
  final changes = StreamController<ReadingActivityStatsDto>.broadcast();
  String date = '2026-12-24';
  int today = 6000;

  ReadingActivityStatsDto get snapshot => ReadingActivityStatsDto(
    totalDurationMs: 43200000,
    todayDurationMs: today,
    todayDate: date,
    upgradeDate: '2026-12-24',
  );

  @override
  Future<void> crateApiReadingActivityRefreshReadingActivityDateFrb({
    required String currentDate,
  }) async {
    if (date != currentDate) {
      date = currentDate;
      today = 0;
      changes.add(snapshot);
    }
  }

  @override
  Stream<ReadingActivityStatsDto>
  crateApiReadingActivityWatchReadingActivityStatsFrb() {
    scheduleMicrotask(() => changes.add(snapshot));
    return changes.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected native call: ${invocation.memberName}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('midnight and foreground restoration refresh today without reading', () {
    final api = _StatsApi();
    RustLib.initMock(api: api);
    addTearDown(RustLib.dispose);
    fakeAsync((async) {
      var now = DateTime(2026, 12, 24, 23, 59, 59);
      final repository = ReadingActivityStatsRepositoryImpl(now: () => now);
      final snapshots = <ReadingActivityStats>[];
      final subscription = repository.watchActivityStats().listen(
        snapshots.add,
      );
      async.flushMicrotasks();
      expect(snapshots.last.todayDuration, const Duration(seconds: 6));
      expect(snapshots.last.showUpgradeNotice, isTrue);
      now = DateTime(2026, 12, 25);
      async.elapse(const Duration(seconds: 1));
      expect(snapshots.last.todayDuration, Duration.zero);
      expect(snapshots.last.totalDuration, const Duration(hours: 12));
      expect(snapshots.last.showUpgradeNotice, isFalse);
      final binding = WidgetsBinding.instance;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      now = DateTime(2026, 12, 26, 8);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      async.flushMicrotasks();
      expect(snapshots.last.todayDate, '2026-12-26');
      expect(snapshots.last.totalDuration, const Duration(hours: 12));
      unawaited(subscription.cancel());
      unawaited(api.changes.close());
      async.flushMicrotasks();
      expect(async.pendingTimers, isEmpty);
    });
  });
}
