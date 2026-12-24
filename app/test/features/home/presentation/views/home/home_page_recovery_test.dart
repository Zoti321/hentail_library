import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/home/domain/home_alert_dismissal.dart';
import 'package:eromi/features/home/domain/home_alert_dismiss_repository.dart';
import 'package:eromi/features/home/domain/home_page_read_models.dart';
import 'package:eromi/features/home/presentation/providers/home_alert_dismiss_repository_provider.dart';
import 'package:eromi/features/home/presentation/providers/home_scan_library_command_provider.dart';
import 'package:eromi/shared/ui/patterns/home/home_library_dashboard_models.dart';
import 'package:eromi/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:eromi/features/home/presentation/views/home/home_page.dart';
import 'package:eromi/features/reading_stats/public.dart';
import 'package:eromi/shared/domain/library/library_age_restriction_filter.dart';
import 'package:eromi/shared/presentation/providers/catalog_state_providers.dart';

import '../../../../../support/pump_localized_app.dart';

const _counts = HomePageCounts(
  comicCount: 0,
  tagCount: 3,
  seriesCount: 4,
  authorCount: 6,
  parodyCount: 1,
  characterCount: 7,
  libraryCount: 1,
);
const _stats = ReadingActivityStats(
  todayDuration: Duration(minutes: 24),
  totalDuration: Duration(hours: 3),
);
const _page = Scaffold(
  body: HomePage(libraryManagementSection: Text('My library')),
);

void main() {
  testWidgets(
    'counts retry keeps reading activity and distinguishes unknown from zero',
    (tester) async {
      configureTestView(tester, const Size(390, 844));
      final counts = StreamController<HomePageCounts>();
      addTearDown(counts.close);
      var reads = 0;
      var activityReads = 0;
      await pumpLocalizedApp(
        tester,
        home: _page,
        overrides: [
          libraryRevisionThrottleBusyStateProvider.overrideWithValue(false),
          libraryComicAgeRestrictionStateProvider.overrideWithValue(
            LibraryAgeRestrictionFilter.unrestricted,
          ),
          homePageCountsProvider.overrideWith(
            (ref, excludeR18) =>
                ++reads == 1 ? counts.stream : Stream.value(_counts),
          ),
          readingActivityStatsProvider.overrideWith((ref) {
            activityReads++;
            return Stream.value(_stats);
          }),
          homeLibraryAlertsStreamProvider.overrideWith(
            (ref) => Stream.value([]),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text('0'), findsNothing);
      expect(find.text('—'), findsWidgets);
      counts.addError(StateError('unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('24 分钟'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('My library'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsNothing);
      expect(find.text('0'), findsOneWidget);
      expect(activityReads, 1);
    },
  );

  testWidgets(
    'counts reuse previous statistics only within the active visibility',
    (tester) async {
      final first = StreamController<HomePageCounts>();
      final restricted = StreamController<HomePageCounts>();
      addTearDown(first.close);
      addTearDown(restricted.close);
      final source = homePageCountsProvider.overrideWith(
        (ref, excludeR18) => excludeR18 ? restricted.stream : first.stream,
      );
      final reading = readingActivityStatsStreamProvider.overrideWith(
        (ref) => Stream.value(_stats),
      );
      final alerts = homeLibraryAlertsStreamProvider.overrideWith(
        (ref) => Stream.value([]),
      );
      Future<void> pump(LibraryAgeRestrictionFilter age) async {
        await pumpLocalizedApp(
          tester,
          home: _page,
          overrides: [
            libraryRevisionThrottleBusyStateProvider.overrideWithValue(false),
            libraryComicAgeRestrictionStateProvider.overrideWithValue(age),
            source,
            reading,
            alerts,
          ],
        );
        await tester.pumpAndSettle();
      }

      await pump(LibraryAgeRestrictionFilter.unrestricted);
      first.add(_counts);
      await tester.pumpAndSettle();
      first.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.text('上次统计'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      await pump(LibraryAgeRestrictionFilter.allAges);
      expect(find.text('0'), findsNothing);
      restricted.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsNothing);
      expect(find.text('统计暂不可用'), findsOneWidget);
      expect(find.text('上次统计'), findsNothing);
    },
  );
  testWidgets(
    'activity failure leaves counts available and retries only activity',
    (tester) async {
      final activity = StreamController<ReadingActivityStats>();
      addTearDown(activity.close);
      var reads = 0;
      var countsReads = 0;
      await pumpLocalizedApp(
        tester,
        home: _page,
        overrides: [
          libraryRevisionThrottleBusyStateProvider.overrideWithValue(false),
          homePageCountsStreamProvider.overrideWith((ref) {
            countsReads++;
            return Stream.value(_counts);
          }),
          readingActivityStatsProvider.overrideWith(
            (ref) => ++reads == 1
                ? activity.stream
                : Stream.value(ReadingActivityStats.empty),
          ),
          homeLibraryAlertsStreamProvider.overrideWith(
            (ref) => Stream.value([]),
          ),
        ],
      );
      activity.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.text('统计暂不可用'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('累计阅读 —'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(find.text('统计暂不可用'), findsNothing);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0 分钟'), findsOneWidget);
      expect(find.text('累计阅读 0 分钟'), findsOneWidget);
      expect(countsReads, 1);
    },
  );
  testWidgets('stale activity and unavailable alerts recover separately', (
    tester,
  ) async {
    configureTestView(tester, const Size(1200, 900));
    final alerts = StreamController<List<HomeLibraryAlert>>();
    final activity = StreamController<ReadingActivityStats>();
    addTearDown(alerts.close);
    addTearDown(activity.close);
    var reads = 0;
    await _pumpHome(
      tester,
      () => ++reads == 1 ? alerts.stream : Stream.value([]),
      _Storage(),
      activity: activity.stream,
    );
    activity.add(_stats);
    alerts.add([_a]);
    await tester.pumpAndSettle();
    expect(find.text('扫描漫画库'), findsOneWidget);
    alerts.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('库提醒暂不可用'), findsOneWidget);
    expect(find.text('扫描漫画库'), findsNothing);
    expect(find.text('24 分钟'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('库提醒暂不可用'), findsNothing);
    activity.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('上次统计'), findsOneWidget);
    expect(find.text('24 分钟'), findsOneWidget);
    activity.add(ReadingActivityStats.empty);
    await tester.pumpAndSettle();
    expect(find.text('上次统计'), findsNothing);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('0 分钟'), findsOneWidget);
    expect(find.text('累计阅读 0 分钟'), findsOneWidget);
  });

  testWidgets(
    'hide is immediate and independent, failures restore only current alerts',
    (tester) async {
      configureTestView(tester, const Size(390, 844));
      final alerts = StreamController<List<HomeLibraryAlert>>();
      addTearDown(alerts.close);
      final storage = _Storage();
      await _pumpHome(tester, () => alerts.stream, storage);
      alerts.add([_a, _b]);
      await tester.pumpAndSettle();
      expect(find.textContaining('private'), findsNothing);
      expect(find.textContaining('连接超时'), findsNothing);
      await tester.tap(find.text('查看详情'));
      await tester.pumpAndSettle();
      expect(find.textContaining('连接超时'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      expect(find.text('内容变化后会再次提示'), findsNWidgets(2));
      await tester.tap(find.text('隐藏此提醒').first);
      await tester.tap(find.text('隐藏此提醒').first);
      await tester.pump();
      expect(find.textContaining('甲库'), findsNothing);
      expect(find.textContaining('乙库'), findsOneWidget);
      await tester.tap(find.text('隐藏此提醒'));
      await tester.pump();
      expect(find.textContaining('乙库'), findsNothing);
      expect(storage.pending, hasLength(2));
      storage.pending[1].complete();
      await tester.pumpAndSettle();
      expect(find.text('隐藏此提醒'), findsNothing);
      storage.pending[0].completeError(StateError('failed'));
      await tester.pumpAndSettle();
      expect(find.text('未能隐藏「甲库」的提醒'), findsOneWidget);
      expect(find.textContaining('乙库'), findsNothing);
      await tester.tap(find.text('重试'));
      await tester.pump();
      expect(find.textContaining('甲库'), findsNothing);
      alerts.add([_aNew, _b]);
      await tester.pumpAndSettle();
      expect(find.textContaining('甲库'), findsOneWidget);
      storage.pending.last.completeError(StateError('stale failure'));
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsNothing);
      expect(find.textContaining('甲库'), findsOneWidget);
      await tester.tap(find.text('隐藏此提醒'));
      await tester.pump();
      alerts.add([_b]);
      await tester.pumpAndSettle();
      storage.pending.last.completeError(StateError('resolved'));
      await tester.pumpAndSettle();
      expect(find.textContaining('甲库'), findsNothing);
    },
  );

  testWidgets('read failure after committed hide only retries reading', (
    tester,
  ) async {
    final storage = _Storage();
    await _pumpHome(tester, () => Stream.value([_a]), storage);
    await tester.pumpAndSettle();
    await tester.tap(find.text('隐藏此提醒'));
    await tester.pump();
    storage.readError = true;
    storage.pending.single.complete();
    await tester.pumpAndSettle();
    expect(find.text('库提醒暂不可用'), findsOneWidget);
    expect(find.textContaining('甲库'), findsNothing);
    storage.readError = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('库提醒暂不可用'), findsNothing);
    expect(find.textContaining('甲库'), findsNothing);
    expect(storage.pending, hasLength(1));
  });
}

const _a = HomeLibraryAlert(
  libraryId: 'a',
  displayName: '甲库',
  kind: HomeLibraryAlertKind.syncFailed,
  lastErrorMessage: 'timeout https://user:private@example.com/private',
);
const _aNew = HomeLibraryAlert(
  libraryId: 'a',
  displayName: '甲库',
  kind: HomeLibraryAlertKind.syncFailed,
  lastErrorMessage: 'permission denied',
);
const _b = HomeLibraryAlert(
  libraryId: 'b',
  displayName: '乙库',
  kind: HomeLibraryAlertKind.staleSync,
);
Future<void> _pumpHome(
  WidgetTester tester,
  Stream<List<HomeLibraryAlert>> Function() alerts,
  _Storage storage, {
  Stream<ReadingActivityStats>? activity,
}) async {
  await pumpLocalizedApp(
    tester,
    home: _page,
    overrides: [
      homePageCountsStreamProvider.overrideWith((ref) => Stream.value(_counts)),
      readingActivityStatsStreamProvider.overrideWith(
        (ref) => activity ?? Stream.value(_stats),
      ),
      homeLibraryAlertsStreamProvider.overrideWith((ref) => alerts()),
      homeAlertDismissRepositoryProvider.overrideWithValue(storage),
      homeAlertSyncStatusProvider.overrideWithValue(
        (_) => HomeLibrarySyncStatus.idle,
      ),
    ],
  );
}

class _Storage implements HomeAlertDismissRepository {
  final entries = <String, HomeAlertDismissEntry>{};
  final pending = <Completer<void>>[];
  bool readError = false;
  @override
  Future<Map<String, HomeAlertDismissEntry>> load() async {
    if (readError) throw StateError('unavailable');
    return Map.of(entries);
  }

  @override
  Future<void> dismiss(HomeLibraryAlert alert, DateTime dismissedAt) async {
    final write = Completer<void>();
    pending.add(write);
    await write.future;
    entries[alert.dismissKey()] = (
      dismissedAtMs: dismissedAt.millisecondsSinceEpoch,
      fingerprint: alert.dismissFingerprint(),
    );
  }

  @override
  Future<void> clearForLibrary(String libraryId) => throw UnimplementedError();
  @override
  Future<void> clearForLibraryKind(
    String libraryId,
    HomeLibraryAlertKind kind,
  ) => throw UnimplementedError();
}
