import 'dart:async';

import 'package:eromi/features/comic/domain/comic_reading_status.dart';
import 'package:eromi/features/comic/presentation/providers/comic_reading_status_providers.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_reading_status_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../support/pump_localized_app.dart';

class _Statuses implements ComicReadingStatusRepository {
  final Map<String, ComicReadingStatus?> values = {};
  bool failRead = false;
  bool failSave = false;
  Completer<ComicReadingStatus?>? pendingRead;
  Completer<void>? pendingSave;
  @override
  Future<ComicReadingStatus?> getStatus(String comicId) async {
    if (failRead) throw StateError('read unavailable');
    if (pendingRead case final pending?) return pending.future;
    return values[comicId];
  }

  @override
  Future<void> setStatus(String comicId, ComicReadingStatus? status) async {
    if (pendingSave case final pending?) await pending.future;
    if (failSave) throw StateError('save unavailable');
    values[comicId] = status;
  }
}

void main() {
  testWidgets(
    'loading is distinct from an unset choice and load failure can retry',
    (tester) async {
      final statuses = _Statuses()
        ..pendingRead = Completer<ComicReadingStatus?>();
      final container = ProviderContainer.test(
        retry: (count, error) => null,
        overrides: [
          comicReadingStatusRepositoryProvider.overrideWithValue(statuses),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: buildLocalizedTestMaterialApp(
            home: const Scaffold(
              body: ComicReadingStatusField(comicId: 'local'),
            ),
          ),
        ),
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('想读'), findsNothing);
      statuses.pendingRead!.complete(ComicReadingStatus.onHold);
      await tester.pumpAndSettle();
      expect(find.text('清除状态'), findsOneWidget);
      statuses.pendingRead = null;
      statuses.failRead = true;
      container.invalidate(comicReadingStatusProvider('local'));
      await tester.pumpAndSettle();
      expect(find.text('阅读状态: 重试'), findsOneWidget);
      statuses.failRead = false;
      await tester.tap(find.text('阅读状态: 重试'));
      await tester.pumpAndSettle();
      expect(find.text('想读'), findsOneWidget);
    },
  );

  testWidgets(
    'failed save retains the current choice and allows another explicit attempt',
    (tester) async {
      final statuses = _Statuses()..failSave = true;
      statuses.values['local'] = ComicReadingStatus.onHold;
      await pumpLocalizedApp(
        tester,
        home: const Scaffold(body: ComicReadingStatusField(comicId: 'local')),
        overrides: [
          comicReadingStatusRepositoryProvider.overrideWithValue(statuses),
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('读过'));
      await tester.pumpAndSettle();
      expect(statuses.values['local'], ComicReadingStatus.onHold);
      statuses.failSave = false;
      await tester.tap(find.text('读过'));
      await tester.pumpAndSettle();
      expect(statuses.values['local'], ComicReadingStatus.read);
    },
  );

  testWidgets('switching Comic during a save keeps the captured write target', (
    tester,
  ) async {
    final statuses = _Statuses()..pendingSave = Completer<void>();
    statuses.values['next'] = ComicReadingStatus.reading;
    var comicId = 'old';
    await pumpLocalizedApp(
      tester,
      home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: Column(
            children: [
              TextButton(
                onPressed: () => setState(() => comicId = 'next'),
                child: const Text('Switch'),
              ),
              ComicReadingStatusField(key: ValueKey(comicId), comicId: comicId),
            ],
          ),
        ),
      ),
      overrides: [
        comicReadingStatusRepositoryProvider.overrideWithValue(statuses),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('搁置'));
    await tester.pump();
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    statuses.pendingSave!.complete();
    await tester.pumpAndSettle();
    expect(statuses.values['old'], ComicReadingStatus.onHold);
    expect(statuses.values['next'], ComicReadingStatus.reading);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reader chooses every status and clears it without a source', (
    tester,
  ) async {
    final statuses = _Statuses();
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(body: ComicReadingStatusField(comicId: 'local')),
      overrides: [
        comicReadingStatusRepositoryProvider.overrideWithValue(statuses),
      ],
    );
    await tester.pumpAndSettle();
    for (final (label, status) in [
      ('想读', ComicReadingStatus.wantToRead),
      ('在读', ComicReadingStatus.reading),
      ('读过', ComicReadingStatus.read),
      ('搁置', ComicReadingStatus.onHold),
      ('抛弃', ComicReadingStatus.dropped),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(statuses.values['local'], status);
      expect(
        tester
            .widget<ChoiceChip>(
              find.ancestor(
                of: find.text(label),
                matching: find.byType(ChoiceChip),
              ),
            )
            .selected,
        isTrue,
      );
    }
    await tester.tap(find.text('清除状态'));
    await tester.pumpAndSettle();
    expect(statuses.values['local'], isNull);
    expect(find.text('清除状态'), findsNothing);
  });
}
