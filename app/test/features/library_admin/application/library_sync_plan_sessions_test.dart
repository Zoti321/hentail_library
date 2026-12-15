import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/application/library_sync_plan_sessions.dart';
import 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_plan_port.dart';

class _Plans extends LibrarySyncPlanSessions {
  final jobs = <Completer<void>>[];
  final released = <String>[];
  @override
  String reserve(String libraryId, ScanMode mode) {
    jobs.add(Completer<void>());
    return jobs.length.toString();
  }

  @override
  Future<void> generate(SyncPlanKey key) => jobs.last.future;
  @override
  void release(SyncPlanKey key) => released.add(key.id);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('ready plan expires 30 minutes after generation completes', (
    tester,
  ) async {
    final plans = _Plans();
    addTearDown(plans.dispose);
    late List<SyncPlanStatus> statuses;
    final subscription = plans.watch().listen((value) => statuses = value);
    addTearDown(subscription.cancel);
    final first = plans.ensure('a', ScanMode.incremental);
    await tester.pump(const Duration(minutes: 2));
    plans.jobs.single.complete();
    await tester.pump();
    await tester.pump(const Duration(minutes: 29));
    expect(statuses.single.phase, SyncPlanPhase.ready);
    expect(plans.ensure('a', ScanMode.incremental).key, first.key);
    await tester.pump(const Duration(minutes: 1));
    expect(statuses, isEmpty);
    expect(plans.released, [first.key.id]);
    expect(plans.ensure('a', ScanMode.incremental).key, isNot(first.key));
  });

  test(
    'leaving keeps one generation, late completion cannot replace a new mode',
    () async {
      final plans = _Plans();
      addTearDown(plans.dispose);
      final LibrarySyncPlanPort port = plans;
      final first = port.ensure('a', ScanMode.incremental);
      expect((await port.watch().first).single.phase, SyncPlanPhase.generating);
      expect(port.ensure('a', ScanMode.incremental).key, first.key);
      final next = port.ensure('a', ScanMode.full);
      expect(plans.jobs, hasLength(2));
      plans.jobs.last.complete();
      await Future<void>.delayed(Duration.zero);
      plans.jobs.first.completeError(Exception('late'));
      await Future<void>.delayed(Duration.zero);
      expect((await port.watch().first).single.phase, SyncPlanPhase.ready);
      expect(port.ensure('a', ScanMode.full).key, next.key);
      port.discard(next.key);
      expect(await port.watch().first, isEmpty);
      expect(plans.released, ['1', '2']);
    },
  );
  test('failure carries detail, retry can be cancelled without affecting another library', () async {
    final plans = _Plans();
    addTearDown(plans.dispose);
    plans.ensure('a', ScanMode.full);
    plans.jobs.first.completeError(Exception('offline'));
    await Future<void>.delayed(Duration.zero);
    expect((await plans.watch().first).single.message, contains('offline'));
    final retry = plans.ensure('a', ScanMode.full);
    plans.ensure('b', ScanMode.full);
    plans.cancel(retry.key);
    plans.jobs[1].complete();
    await Future<void>.delayed(Duration.zero);
    expect((await plans.watch().first).map((s) => s.phase), [
      SyncPlanPhase.cancelled,
      SyncPlanPhase.generating,
    ]);
  });
}
