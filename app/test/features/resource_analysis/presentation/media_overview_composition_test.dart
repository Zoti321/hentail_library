import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/library_admin/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/features/resource_analysis/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/public/widgets.dart';
import 'package:hentai_library/features/resource_metadata/public/providers.dart';
import 'package:hentai_library/features/resource_metadata/public/widgets.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../support/fakes/observation_test_gateway.dart';
import '../../../support/fakes/resource_metadata_test_gateway.dart';
import '../../../support/fakes/settings_test_fakes.dart';
import '../../../support/pump_localized_app.dart';

class _Libraries extends LibrariesNotifier {
  @override
  Future<LibrariesState> build() async => const LibrariesState(
    libraries: [
      (
        libraryId: 'lib',
        kind: 'local',
        catalogKind: 'comic',
        rootPath: '/Comics',
        name: '本地漫画库',
        enabledResourceFormatCategories: [],
        username: '',
        allowHttp: false,
        scanOnStartup: false,
        scanInterval: ScanInterval.disabled,
        pinned: false,
        sidebarOrder: 0,
      ),
    ],
  );
}

class _TrashRepo implements ComicTrashRepository {
  @override
  Future<TrashedComicCounts> countTrashed() async =>
      (total: 3, local: 2, remote: 1);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Navigator implements AppNavigator {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _pump(WidgetTester tester) async {
  configureTestView(tester, const Size(1200, 1400));
  await pumpLocalizedApp(
    tester,
    overrides: <Override>[
      ...domainEventBusOverrides(),
      writebackGatewayProvider.overrideWithValue(ResourceMetadataTestGateway()),
      observationGatewayProvider.overrideWithValue(
        ObservationTestGateway(
          rows: [
            MediaObservation(
              resourceKey: 'comic:a',
              libraryId: 'lib',
              resourceKind: 'comic',
              accessibility: MediaObservationAccessibility.accessible,
              lastCheckedAt: 1_700_000_000_000,
              comicId: 'a',
            ),
          ],
          findings: const [
            ReconciliationFinding(
              kind: ReconciliationFindingKind.missingResource,
              libraryId: 'lib',
              resourceKey: 'comic:missing',
              resourceKind: 'comic',
              catalogEntryId: 'missing',
            ),
          ],
        ),
      ),
      comicTrashRepositoryProvider.overrideWithValue(_TrashRepo()),
      appNavigatorProvider.overrideWithValue(_Navigator()),
      librariesProvider.overrideWith(_Libraries.new),
      settingsProvider.overrideWith(() => FakeSettingsNotifier()),
    ],
    home: M3ETheme(
      data: buildAppM3eThemeData(Brightness.light),
      child: const MediaPage(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Media overview composes analysis, writeback, and Comic trash blocks',
    (WidgetTester tester) async {
      await _pump(tester);
      final AppLocalizations l10n = AppLocalizations.of(
        tester.element(find.byType(MediaPage)),
      );

      expect(find.text(l10n.mediaAnalysisSection), findsOneWidget);
      expect(find.text(l10n.mediaObservationCached), findsOneWidget);
      expect(find.text(l10n.mediaCheckAction), findsOneWidget);
      expect(find.text(l10n.mediaReconciliationSection), findsOneWidget);
      expect(find.text('11'), findsWidgets);
      expect(find.text('9'), findsWidgets);

      expect(find.text(l10n.mediaWritingOverview), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byType(WritebackSetting),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(WritebackSetting), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byType(ComicTrashMediaSummary),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(ComicTrashMediaSummary), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ComicTrashMediaSummary),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
