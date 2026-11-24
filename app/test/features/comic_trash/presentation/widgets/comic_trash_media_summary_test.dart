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

Future<void> _pump(
  WidgetTester tester, {
  required TrashedComicCounts counts,
  required _RecordingNavigator navigator,
}) async {
  await pumpLocalizedApp(
    tester,
    home: const Scaffold(body: ComicTrashMediaSummary()),
    overrides: <Override>[
      ...domainEventBusOverrides(),
      comicTrashRepositoryProvider.overrideWithValue(_CountsRepo(counts)),
      appNavigatorProvider.overrideWithValue(navigator),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'shows Comic trash total and opens TrashPage via AppNavigator',
    (WidgetTester tester) async {
      final _RecordingNavigator navigator = _RecordingNavigator();
      await _pump(
        tester,
        counts: (total: 7, local: 5, remote: 2),
        navigator: navigator,
      );

      final AppLocalizations l10n = AppLocalizations.of(
        tester.element(find.byType(ComicTrashMediaSummary)),
      );
      expect(find.text(l10n.navTrash), findsWidgets);
      expect(find.text('7'), findsOneWidget);
      expect(find.text(l10n.homeTrashCardCaption), findsOneWidget);

      await tester.tap(find.byType(SettingsNavigationTile));
      await tester.pump();

      expect(navigator.pushTrashCalls, 1);
    },
  );
}
