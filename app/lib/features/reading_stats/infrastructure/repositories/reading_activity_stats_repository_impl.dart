import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats_repository.dart';
import 'package:eromi/features/reading_stats/domain/record_read_session_activity_command.dart';
import 'package:eromi/infrastructure/frb/frb_call_guard.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';
import 'package:eromi/src/rust/api/reading_activity.dart' as rust;

class ReadingActivityStatsRepositoryImpl
    implements ReadingActivityStatsRepository {
  const ReadingActivityStatsRepositoryImpl({DateTime Function()? now})
    : _now = now;

  final DateTime Function()? _now;
  DateTime _localNow() => _now?.call() ?? DateTime.now();

  String _localDate() {
    final now = _localNow();
    return '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  @override
  Stream<ReadingActivityStats> watchActivityStats() {
    late final StreamController<ReadingActivityStats> controller;
    StreamSubscription<ReadingActivityStats>? subscription;
    Timer? midnight;
    AppLifecycleListener? lifecycle;
    var cancelled = false;

    late void Function() scheduleMidnight;

    Future<void> refresh() async {
      try {
        await refreshDate();
      } catch (error, stack) {
        if (!cancelled) controller.addError(error, stack);
      } finally {
        scheduleMidnight();
      }
    }

    scheduleMidnight = () {
      midnight?.cancel();
      if (cancelled) return;
      final now = _localNow();
      final next = DateTime(now.year, now.month, now.day + 1);
      midnight = Timer(next.difference(now), () {
        unawaited(refresh());
      });
    };

    Future<void> start() async {
      try {
        await refreshDate();
        if (cancelled) return;
        subscription = guardFrbStream(
          () => rust.watchReadingActivityStatsFrb().map(_mapStats),
          fallbackMessage: '读取阅读时长失败',
        ).listen(controller.add, onError: controller.addError);
        lifecycle = AppLifecycleListener(onResume: () => unawaited(refresh()));
      } catch (error, stack) {
        if (!cancelled) controller.addError(error, stack);
      } finally {
        scheduleMidnight();
      }
    }

    controller = StreamController<ReadingActivityStats>(
      onListen: () => unawaited(start()),
      onCancel: () async {
        cancelled = true;
        midnight?.cancel();
        lifecycle?.dispose();
        await subscription?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<void> refreshDate() => guardFrb(
    () => rust.refreshReadingActivityDateFrb(currentDate: _localDate()),
    fallbackMessage: '更新今日阅读日期失败',
  );

  @override
  Future<void> recordSessionActivity({
    required List<ReadingDurationSegment> segments,
  }) => guardFrb(
    () => rust.recordReadingActivityFrb(
      currentDate: _localDate(),
      segments: [
        for (final segment in segments)
          rust.ReadingDurationSegmentDto(
            localDate: segment.localDate,
            durationMs: segment.duration.inMilliseconds,
          ),
      ],
    ),
    fallbackMessage: '写入阅读时长失败',
  );

  ReadingActivityStats _mapStats(rust.ReadingActivityStatsDto dto) =>
      ReadingActivityStats(
        totalDuration: Duration(milliseconds: dto.totalDurationMs.toInt()),
        todayDuration: Duration(milliseconds: dto.todayDurationMs.toInt()),
        todayDate: dto.todayDate,
        upgradeDate: dto.upgradeDate,
      );
}
