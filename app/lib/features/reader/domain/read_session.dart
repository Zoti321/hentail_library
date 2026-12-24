import 'package:eromi/features/reader/domain/reading_duration_accrual_domain_service.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/features/reader/domain/value_objects/read_session_page_index.dart';

/// 非无痕 Read session 实体：当前页与前台阅读时长（ADR-0005 / ADR-0038）。
///
/// 无痕路径不创建本实体。进度落盘与活动上报由 application Coordinator 编排。
final class ReadSession {
  ReadSession({
    required this.comic,
    required int initialPageIndex,
    required Duration this._foregroundStartedAt,
    DateTime? foregroundLocalStartedAt,
  }) : _pageIndex = ReadSessionPageIndex.tryParse(
         _clampInitialPage(initialPageIndex, comic.pageCount),
         totalPages: comic.pageCount > 0 ? comic.pageCount : 0,
       ),
       _foregroundLocalStartedAt = foregroundLocalStartedAt;

  static int _clampInitialPage(int pageIndex, int pageCount) {
    if (pageCount > 0) {
      return pageIndex.clamp(1, pageCount);
    }
    return pageIndex < 1 ? 1 : pageIndex;
  }

  final ReaderComicRef comic;
  ReadSessionPageIndex _pageIndex;
  // All interval readings share the application-supplied monotonic clock origin.
  Duration? _foregroundStartedAt;
  Duration _accruedForeground = Duration.zero;
  DateTime? _foregroundLocalStartedAt;
  Duration _sessionForeground = Duration.zero;
  final List<({DateTime date, Duration duration})> _pendingDurations = [];

  /// Qualification belongs to the whole open, including paused fragments.
  List<({DateTime date, Duration duration})> get qualifiedDurations =>
      ReadingDurationAccrualDomainService.accruedDuration(
            incognito: false,
            foregroundElapsed: _sessionForeground,
          ) !=
          null
      ? List.unmodifiable(_pendingDurations)
      : const [];

  void acknowledgeDurations(int count) =>
      _pendingDurations.removeRange(0, count);

  void restoreDurations(List<({DateTime date, Duration duration})> durations) =>
      _pendingDurations.insertAll(0, durations);

  String get comicId => comic.comicId;

  int get pageIndex => _pageIndex.value;

  /// 更新当前页；与构造同形用 [comic.pageCount] 做上界断言（`pageCount <= 0` 时仅验 1-based）。
  void updatePage(int pageIndex) {
    _pageIndex = ReadSessionPageIndex.tryParse(
      pageIndex,
      totalPages: comic.pageCount > 0 ? comic.pageCount : 0,
    );
  }

  void pauseForeground(Duration now) {
    final Duration? started = _foregroundStartedAt;
    if (started == null) {
      return;
    }
    final Duration elapsed = now - started;
    // A malformed clock must not subtract previously accrued reading time.
    if (!elapsed.isNegative) {
      _accruedForeground += elapsed;
      _sessionForeground += elapsed;
      final DateTime? localStart = _foregroundLocalStartedAt;
      if (localStart != null && elapsed > Duration.zero) {
        _attributeDuration(localStart, elapsed);
      }
    }
    _foregroundStartedAt = null;
  }

  void resumeForeground(Duration now, {DateTime? localNow}) {
    if (_foregroundStartedAt != null) return;
    _foregroundStartedAt = now;
    _foregroundLocalStartedAt = localNow;
  }

  void _attributeDuration(DateTime start, Duration elapsed) {
    // Monotonic elapsed is authoritative. Wall-clock jumps never create time.
    var cursor = start;
    var remaining = elapsed;
    while (remaining > Duration.zero) {
      final midnight = DateTime(cursor.year, cursor.month, cursor.day + 1);
      final untilMidnight = midnight.difference(cursor);
      final portion = remaining < untilMidnight ? remaining : untilMidnight;
      _pendingDurations.add((
        date: DateTime(cursor.year, cursor.month, cursor.day),
        duration: portion,
      ));
      remaining -= portion;
      cursor = midnight;
    }
  }

  /// 取出并清零当前前台累计时长（含进行中的前台段）。
  Duration takeForegroundElapsed(Duration now) {
    pauseForeground(now);
    final Duration elapsed = _accruedForeground;
    _accruedForeground = Duration.zero;
    return elapsed;
  }
}
