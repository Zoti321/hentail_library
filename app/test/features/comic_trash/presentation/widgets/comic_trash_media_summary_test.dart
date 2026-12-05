import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

class _CountsRepo implements ComicTrashRepository {
  _CountsRepo(this.counts);

  final TrashedComicCounts counts;

  @override
  Future<TrashedComicCounts> countTrashed() async => counts;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingNavigator implements AppNavigator {
  int pushTrashCalls = 0;

  @override
  void pushTrash() => pushTrashCalls += 1;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FailOnceCountsRepo implements ComicTrashRepository {
  _FailOnceCountsRepo(this.counts);

  final TrashedComicCounts counts;
  int countCalls = 0;

  @override
  Future<TrashedComicCounts> countTrashed() async {
    countCalls += 1;
    if (countCalls == 1) throw StateError('temporary failure');
    return counts;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PendingCountsRepo implements ComicTrashRepository {
  _PendingCountsRepo(this.pendingCounts);

  final Future<TrashedComicCounts> pendingCounts;

  @override
  Future<TrashedComicCounts> countTrashed() => pendingCounts;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester, {
  required ComicTrashRepository repository,
  required _RecordingNavigator navigator,
  bool settle = true,
}) async {
  await pumpLocalizedApp(
    tester,
    home: const Scaffold(body: ComicTrashMediaSummary()),
    overrides: <Override>[
      ...domainEventBusOverrides(),
      comicTrashRepositoryProvider.overrideWithValue(repository),
      appNavigatorProvider.overrideWithValue(navigator),
    ],
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows Comic trash total and opens TrashPage via AppNavigator', (
    WidgetTester tester,
  ) async {
    final _RecordingNavigator navigator = _RecordingNavigator();
    await _pump(
      tester,
      repository: _CountsRepo((total: 7, local: 5, remote: 2)),
      navigator: navigator,
    );

    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(ComicTrashMediaSummary)),
    );
    expect(find.text(l10n.navTrash), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text(l10n.homeTrashCardCaption), findsOneWidget);

    await tester.tap(find.byType(SettingsNavigationTile));
    await tester.pump();

    expect(navigator.pushTrashCalls, 1);
  });

  testWidgets('shows one Trash title and the zero count', (
    WidgetTester tester,
  ) async {
    final _RecordingNavigator navigator = _RecordingNavigator();
    await _pump(
      tester,
      repository: _CountsRepo((total: 0, local: 0, remote: 0)),
      navigator: navigator,
    );

    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(ComicTrashMediaSummary)),
    );
    expect(find.text(l10n.navTrash), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.byType(SettingsNavigationTile), findsOneWidget);
  });

  testWidgets('keeps the navigation row in loading state until counts load', (
    WidgetTester tester,
  ) async {
    final Completer<TrashedComicCounts> pendingCounts =
        Completer<TrashedComicCounts>();
    final _RecordingNavigator navigator = _RecordingNavigator();
    await _pump(
      tester,
      repository: _PendingCountsRepo(pendingCounts.future),
      navigator: navigator,
      settle: false,
    );

    expect(find.byType(SettingsNavigationTile), findsNothing);

    pendingCounts.complete((total: 2, local: 2, remote: 0));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsNavigationTile), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('retries the summary after a failed load', (
    WidgetTester tester,
  ) async {
    final _FailOnceCountsRepo repository = _FailOnceCountsRepo((
      total: 3,
      local: 3,
      remote: 0,
    ));
    final _RecordingNavigator navigator = _RecordingNavigator();
    await _pump(tester, repository: repository, navigator: navigator);

    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(ComicTrashMediaSummary)),
    );
    expect(find.text(l10n.shellLoadFailed), findsOneWidget);
    expect(find.byType(SettingsNavigationTile), findsNothing);

    await tester.tap(find.byType(SettingsActionTile));
    await tester.pumpAndSettle();

    expect(repository.countCalls, 2);
    expect(find.text(l10n.navTrash), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });
}
