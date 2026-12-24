import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';
import 'package:eromi/features/reading_stats/infrastructure/repositories/reading_activity_stats_repository_impl.dart';
import 'package:eromi/src/rust/api/reading_activity.dart';
import 'package:eromi/src/rust/frb_generated.dart';

// The external native boundary is simulated; repository lifecycle is real.
class _StatsApi implements RustLibApi {
  final changes = StreamController<ReadingActivityStatsDto>();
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
  crateApiReadingActivityWatchReadingActivityStatsFrb() async* {
    yield snapshot;
    yield* changes.stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected native call: ${invocation.memberName}');
}

void main() {
  testWidgets('midnight and foreground restoration refresh today without reading', (
    tester,
  ) async {
    final api = _StatsApi();
    RustLib.initMock(api: api);
    addTearDown(RustLib.dispose);
    var now = DateTime(2026, 12, 24, 23, 59, 59);
    final repository = ReadingActivityStatsRepositoryImpl(now: () => now);
    final snapshots = <ReadingActivityStats>[];
    final subscription = repository.watchActivityStats().listen(snapshots.add);
    for (var i = 0; i < 4; i++) { await tester.pump(); }
    expect(snapshots.last.todayDuration, const Duration(seconds: 6));
    expect(snapshots.last.showUpgradeNotice, isTrue);

    now = DateTime(2026, 12, 25);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(snapshots.last.todayDuration, Duration.zero);
    expect(snapshots.last.totalDuration, const Duration(hours: 12));
    expect(snapshots.last.showUpgradeNotice, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = DateTime(2026, 12, 26, 8);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(snapshots.last.todayDate, '2026-12-26');
    expect(snapshots.last.totalDuration, const Duration(hours: 12));

    await subscription.cancel();
    await api.changes.close();
  });
}
