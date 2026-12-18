import 'dart:typed_data';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/publication_date_recognition/public.dart';
import 'package:hentai_library/features/publication_date_recognition/application/recognition_review.dart';

import '../../support/pump_localized_app.dart';

class FakeRecognitionGateway implements PublicationRecognitionGateway {
  bool isReady = true;
  Object? readinessError;
  int runs = 0, preparations = 0;
  int? processedPages;
  final starts = <({int pages, bool confirm, List<String>? ids})>[];
  List<RecognitionReport> saved = [];
  final reviews = <RecognitionReview>[];
  @override
  Future<({String libraryId, bool supported})> scopeForComic(
    String comicId,
  ) async => (libraryId: 'library', supported: true);
  @override
  Future<bool> ready() async {
    if (readinessError case final Object error) throw error;
    return isReady;
  }

  @override
  Future<void> prepare() async {
    preparations++;
    isReady = true;
  }

  @override
  Future<List<RecognitionReport>> reports() async => saved;
  @override
  Future<RecognitionReport> start({
    required String libraryId,
    List<String>? comicIds,
    required int trailingPages,
    required bool requireConfirmation,
  }) async {
    starts.add((
      pages: trailingPages,
      confirm: requireConfirmation,
      ids: comicIds,
    ));
    final report = RecognitionReport(
      id: 'task-${starts.length}',
      libraryId: libraryId,
      state: 'Pending',
      entries: const [],
    );
    saved = [report];
    return report;
  }

  @override
  Stream<RecognitionReport> run(RecognitionReport report) async* {
    runs++;
    yield RecognitionReport(
      id: report.id,
      libraryId: report.libraryId,
      state: 'Complete',
      entries: report.entries,
      processedPages: processedPages,
    );
  }

  @override
  Future<RecognitionReport> refresh(String id) async =>
      saved.firstWhere((r) => r.id == id);
  @override
  Future<void> cancel(String id) async {}
  @override
  Future<RecognitionReport> retry(String id, List<String> ids) => refresh(id);
  @override
  Future<RecognitionReport> review(
    RecognitionReport report,
    List<RecognitionReview> decisions,
  ) async {
    reviews.addAll(decisions);
    return report;
  }

  @override
  Future<Uint8List> evidence(
    String taskId,
    RecognitionEntry entry,
    int page,
  ) async => throw StateError('Source changed');
}

class ProgressRecognitionGateway extends FakeRecognitionGateway
    implements PublicationModelPreparation {
  final finish = Completer<void>();
  @override
  Future<void> prepareWithProgress(void Function(int, int?) onProgress) async {
    onProgress(1048576, 2097152);
    await finish.future;
    isReady = true;
  }
}

class CancellablePreparationGateway extends ProgressRecognitionGateway
    implements PublicationModelPreparationCancellation {
  int cancellations = 0;
  @override
  void cancelPreparation() {
    cancellations++;
    if (!finish.isCompleted) {
      finish.completeError(StateError('Setup cancelled'));
    }
  }
}

Future<void> open(
  WidgetTester tester,
  FakeRecognitionGateway gateway, {
  List<String>? ids,
}) async {
  configureTestView(tester, const Size(1100, 900));
  await pumpLocalizedApp(
    tester,
    locale: const Locale('en'),
    home: PublicationDateRecognitionDialog(
      gateway: gateway,
      libraryId: 'library',
      comicIds: ids,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final removeRoute in [false, true]) {
    testWidgets(
      'model setup cancels on ${removeRoute ? 'route removal' : 'Cancel'}',
      (tester) async {
        final gateway = CancellablePreparationGateway()..isReady = false;
        await open(tester, gateway);
        await tester.tap(find.text('Prepare models / retry'));
        await tester.pump();
        if (removeRoute) {
          await tester.pumpWidget(const SizedBox.shrink());
        } else {
          await tester.tap(find.text('Cancel'));
        }
        await tester.pumpAndSettle();
        expect(gateway.cancellations, 1);
        expect(gateway.starts, isEmpty);
        if (!removeRoute) {
          expect(find.textContaining('Setup cancelled'), findsOneWidget);
          expect(find.text('Prepare models / retry'), findsOneWidget);
        }
      },
    );
  }
  testWidgets('root dialog preserves the launching subtree locale', (
    tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      locale: const Locale('en'),
      wrapProviderScope: true,
      home: Builder(
        builder: (root) => Localizations.override(
          context: root,
          locale: const Locale('zh'),
          child: Consumer(
            builder: (context, ref, child) => TextButton(
              onPressed: () => unawaited(
                openPublicationDateRecognition(
                  context: context,
                  ref: ref,
                  libraryId: 'remote',
                  supported: false,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('识别发布日期'), findsOneWidget);
    expect(find.text('仅支持本地漫画库，远程资源不会被读取。'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);
  });
  testWidgets(
    'new tasks default to ten pages and confirmation for selected scope',
    (tester) async {
      final gateway = FakeRecognitionGateway();
      await open(tester, gateway, ids: ['comic-a', 'comic-b']);
      expect(find.text('Scope: 2 selected Comics'), findsOneWidget);
      await tester.tap(find.text('Start recognition'));
      await tester.pumpAndSettle();
      expect(gateway.starts.single.pages, 10);
      expect(gateway.starts.single.confirm, isTrue);
      expect(gateway.starts.single.ids, ['comic-a', 'comic-b']);
      expect(gateway.runs, 1);
    },
  );
  testWidgets(
    'task shows current-run processed pages without inventing reopened progress',
    (tester) async {
      final gateway = FakeRecognitionGateway()..processedPages = 3;
      await open(tester, gateway);
      expect(find.text('Pages processed in this run: 3'), findsNothing);
      await tester.tap(find.text('Start recognition'));
      await tester.pumpAndSettle();
      expect(find.text('Pages processed in this run: 3'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Report 1').last);
      await tester.pumpAndSettle();
      expect(find.text('Pages processed in this run: 3'), findsNothing);
    },
  );
  testWidgets('invalid page counts disable start and do not create work', (
    tester,
  ) async {
    final gateway = FakeRecognitionGateway();
    await open(tester, gateway);
    await tester.enterText(find.byType(TextField).first, '0');
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start recognition'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('Enter a positive whole number'), findsOneWidget);
    expect(gateway.starts, isEmpty);
  });
  testWidgets(
    'explicit skip applies to a task and a fresh dialog requires review again',
    (tester) async {
      final gateway = FakeRecognitionGateway();
      await open(tester, gateway);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('Start recognition'));
      await tester.pumpAndSettle();
      expect(gateway.starts.single.confirm, isFalse);
      await tester.tap(find.text('Start recognition'));
      await tester.pumpAndSettle();
      expect(gateway.starts.length, 2);
      expect(gateway.starts.last.confirm, isTrue);
      await tester.pumpWidget(const SizedBox());
      await open(tester, gateway);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
    },
  );
  testWidgets('model preparation is explicit and must finish before start', (
    tester,
  ) async {
    final gateway = FakeRecognitionGateway()..isReady = false;
    await open(tester, gateway);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start recognition'),
          )
          .onPressed,
      isNull,
    );
    expect(gateway.preparations, 0);
    await tester.tap(find.text('Prepare models / retry'));
    await tester.pumpAndSettle();
    expect(gateway.preparations, 1);
    expect(find.text('Offline models ready'), findsOneWidget);
    expect(gateway.starts, isEmpty);
  });
  testWidgets(
    'reopening a saved interrupted report never resumes recognition',
    (tester) async {
      final gateway = FakeRecognitionGateway()
        ..saved = [
          const RecognitionReport(
            id: 'old',
            libraryId: 'library',
            state: 'Interrupted',
            entries: [],
          ),
        ];
      await open(tester, gateway);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Report 1').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Interrupted; retry explicitly to continue'),
        findsWidgets,
      );
      expect(gateway.runs, 0);
      expect(gateway.starts, isEmpty);
    },
  );
  testWidgets(
    'saved reports remain reviewable when the OCR runtime cannot initialize',
    (tester) async {
      final gateway = FakeRecognitionGateway()
        ..readinessError = StateError('Native runtime unavailable')
        ..saved = [
          const RecognitionReport(
            id: 'old',
            libraryId: 'library',
            state: 'Interrupted',
            entries: [],
          ),
        ];
      await open(tester, gateway);
      expect(find.textContaining('Native runtime unavailable'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Report 1').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Interrupted; retry explicitly to continue'),
        findsWidgets,
      );
      expect(gateway.runs, 0);
    },
  );
  testWidgets(
    'recognized date with warnings remains manually reviewable without a rescan',
    (tester) async {
      const entry = RecognitionEntry(
        comicId: 'warned',
        path: 'warned.cbz',
        attempt: 1,
        outcome: 'ReviewNeeded',
        oldDate: null,
        locked: false,
        candidates: [
          RecognitionCandidate(
            index: 0,
            date: '2025-06-01',
            text: 'Publication date 2025/06/01',
            status: 'Ambiguous',
          ),
        ],
        evidence: [],
        errors: [],
        safeCandidate: null,
        execution: 'Complete',
        warnings: [
          RecognitionWarning(page: 0, detail: 'Uncertain illustration text'),
        ],
        autoApplyEligible: false,
        autoApplyBlockers: [
          'QualityWarnings',
          'MissingCompleteFirstPublicationDate',
        ],
      );
      final gateway = FakeRecognitionGateway()
        ..saved = [
          const RecognitionReport(
            id: 'old',
            libraryId: 'library',
            state: 'Complete',
            entries: [entry],
          ),
        ];
      await open(tester, gateway);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Report 1').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('warned.cbz'));
      await tester.tap(find.text('warned.cbz'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Date recognized; confirmation required'),
        findsWidgets,
      );
      expect(find.text('2025-06-01'), findsOneWidget);
      expect(find.text('Uncertain illustration text'), findsNothing);
      final review = find.widgetWithText(TextButton, 'Review');
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      final confirm = find.widgetWithText(FilledButton, 'Confirm');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2025-06-01').last);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(gateway.reviews.single.candidate, 0);
      expect(gateway.runs, 0);
      expect(entry.safeToAccept, isFalse);
      expect(entry.needsRetry, isFalse);
    },
  );
  testWidgets(
    'model preparation reports byte progress until readiness is verified',
    (tester) async {
      final gateway = ProgressRecognitionGateway()..isReady = false;
      await open(tester, gateway);
      await tester.tap(find.text('Prepare models / retry'));
      await tester.pump();
      expect(find.text('Downloading models: 1.0 / 2.0 MiB'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Start recognition'),
            )
            .onPressed,
        isNull,
      );
      gateway.finish.complete();
      await tester.pumpAndSettle();
      expect(find.text('Offline models ready'), findsOneWidget);
    },
  );

  testWidgets('locked corrections require individual overwrite permission', (
    tester,
  ) async {
    const entry = RecognitionEntry(
      comicId: 'locked',
      path: 'locked.cbz',
      attempt: 1,
      outcome: 'Conflict',
      oldDate: '2020-01-01',
      locked: true,
      candidates: [
        RecognitionCandidate(
          index: 0,
          date: '2024-02-29',
          text: 'First published 2024-02-29',
          status: 'FirstPublication',
        ),
      ],
      evidence: [],
      errors: [],
      safeCandidate: 0,
    );
    final gateway = FakeRecognitionGateway()
      ..saved = [
        const RecognitionReport(
          id: 'old',
          libraryId: 'library',
          state: 'Complete',
          entries: [entry],
        ),
      ];
    await open(tester, gateway);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Report 1').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('locked.cbz'));
    await tester.tap(find.text('locked.cbz'));
    await tester.pumpAndSettle();
    final review = find.widgetWithText(TextButton, 'Review');
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '2024-02-29');
    await tester.pump();
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.tap(find.text('Replace this existing or locked date'));
    await tester.pump();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(gateway.reviews.single.overwrite, isTrue);
    expect(gateway.reviews.single.correctedDate, '2024-02-29');
  });
  test('same-date grouping retains the eligible evidence index', () {
    const entry = RecognitionEntry(
      comicId: 'same-date',
      path: 'same-date.cbz',
      attempt: 1,
      outcome: 'ReviewNeeded',
      oldDate: null,
      locked: false,
      candidates: [
        RecognitionCandidate(
          index: 0,
          date: '2025-06-01',
          text: 'Printing 2025-06-01',
          status: 'Excluded',
        ),
        RecognitionCandidate(
          index: 1,
          date: '2025-06-01',
          text: 'First published 2025-06-01',
          status: 'FirstPublication',
        ),
      ],
      evidence: [],
      errors: [],
      safeCandidate: 1,
      autoApplyEligible: true,
    );
    expect(entry.distinctCandidates.single.index, 1);
    expect(entry.safeToAccept, isTrue);
  });
  test('bulk review only authorizes safe empty latest attempts', () {
    RecognitionEntry entry(
      String id, {
      int attempt = 1,
      String? oldDate,
      bool locked = false,
      String outcome = 'ReviewNeeded',
    }) => RecognitionEntry(
      comicId: id,
      path: id,
      attempt: attempt,
      outcome: outcome,
      oldDate: oldDate,
      locked: locked,
      candidates: const [],
      evidence: const [],
      errors: const [],
      safeCandidate: 0,
    );
    final report = RecognitionReport(
      id: 'task',
      libraryId: 'library',
      state: 'Complete',
      entries: [
        entry('safe'),
        entry('locked', locked: true),
        entry('existing', oldDate: '2020-01-01'),
        entry('stale'),
        entry('stale', attempt: 2, outcome: 'Stale'),
      ],
    );
    final decisions = safeRecognitionReviews(report, {
      'safe',
      'locked',
      'existing',
      'stale',
    });
    expect(decisions.map((d) => d.entry.comicId), ['safe']);
    expect(decisions.single.overwrite, isFalse);
    expect(report.entries.length, 5);
  });
  test('date correction validates complete calendar dates without inventing components', () {
    expect(validRecognitionCorrection('2024-02-29'), isTrue);
    for (final value in ['2023-02-29', '2024-02', '2024-2-29', '1969-12-31']) {
      expect(validRecognitionCorrection(value), isFalse, reason: value);
    }
  });
}
