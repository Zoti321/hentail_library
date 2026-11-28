import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/image_set_library/public.dart';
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
  _Libraries([this.libraries = const <LocalLibrary>[_localComic]]);

  final List<LocalLibrary> libraries;

  static const LocalLibrary _localComic = (
    libraryId: 'lib',
    kind: 'local',
    catalogKind: 'comic',
    rootPath: '/Comics',
    name: '本地漫画库',
    enabledResourceFormatCategories: <ResourceFormatCategory>[],
    username: '',
    allowHttp: false,
    scanOnStartup: false,
    scanInterval: ScanInterval.disabled,
    pinned: false,
    sidebarOrder: 0,
  );

  @override
  Future<LibrariesState> build() async => LibrariesState(libraries: libraries);
}

class _TrashRepo implements ComicTrashRepository {
  @override
  Future<TrashedComicCounts> countTrashed() async =>
      (total: 3, local: 2, remote: 1);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnclassifiedPort implements UnclassifiedResourcesPort {
  @override
  Future<UnclassifiedResourcesSummary> summarize({
    required String libraryId,
  }) async => UnclassifiedResourcesSummary(
    libraryId: libraryId,
    total: 5,
    rootCount: 2,
    underSetCount: 3,
  );
}

class _ImageSetTrashPort implements ImageSetTrashPort {
  @override
  Future<TrashedImageSetCounts> countTrashed() async =>
      (total: 4, local: 4, remote: 0);
}

class _Navigator implements AppNavigator {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

LocalLibrary _library({
  required String libraryId,
  required String kind,
  required String catalogKind,
  required String name,
}) => (
  libraryId: libraryId,
  kind: kind,
  catalogKind: catalogKind,
  rootPath: '/$libraryId',
  name: name,
  enabledResourceFormatCategories: const <ResourceFormatCategory>[],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);

Future<void> _pump(
  WidgetTester tester, {
  ObservationTestGateway? observation,
  List<LocalLibrary>? libraries,
}) async {
  configureTestView(tester, const Size(1200, 1400));
  await pumpLocalizedApp(
    tester,
    overrides: <Override>[
      ...domainEventBusOverrides(),
      writebackGatewayProvider.overrideWithValue(ResourceMetadataTestGateway()),
      observationGatewayProvider.overrideWithValue(
        observation ??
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
      unclassifiedResourcesPortProvider.overrideWithValue(_UnclassifiedPort()),
      imageSetTrashPortProvider.overrideWithValue(_ImageSetTrashPort()),
      appNavigatorProvider.overrideWithValue(_Navigator()),
      librariesProvider.overrideWith(
        () => _Libraries(libraries ?? const <LocalLibrary>[_Libraries._localComic]),
      ),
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
    'Media overview composes analysis, writeback, unclassified, and trash blocks',
    (WidgetTester tester) async {
      await _pump(
        tester,
        libraries: <LocalLibrary>[
          _Libraries._localComic,
          _library(
            libraryId: 'local-images',
            kind: 'local',
            catalogKind: 'image_set',
            name: '本地图集库',
          ),
        ],
      );
      final AppLocalizations l10n = AppLocalizations.of(
        tester.element(find.byType(MediaPage)),
      );

      expect(find.text(l10n.mediaAnalysisSection), findsOneWidget);
      expect(find.text(l10n.mediaObservationExplainer), findsOneWidget);
      expect(find.text(l10n.mediaObservationCached), findsOneWidget);
      expect(find.text(l10n.mediaCheckAction), findsOneWidget);
      expect(find.text(l10n.mediaReconciliationSection), findsOneWidget);
      expect(find.text('11'), findsWidgets);
      expect(find.text('9'), findsWidgets);

      expect(find.text(l10n.mediaWritingOverview), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(l10n.mediaLibrarySettings),
        400,
        scrollable: find.byType(Scrollable).first,
      );

      await tester.scrollUntilVisible(
        find.text(l10n.mediaUnclassifiedSection),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(UnclassifiedMediaSummary), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(UnclassifiedMediaSummary),
          matching: find.text('5'),
        ),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byType(ComicTrashMediaSummary),
        400,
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

      await tester.scrollUntilVisible(
        find.text(l10n.mediaImageSetTrashSection),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(ImageSetTrashMediaSummary), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ImageSetTrashMediaSummary),
          matching: find.text('4'),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Check only probes analysis-scope libraries',
    (WidgetTester tester) async {
      final ObservationTestGateway observation = ObservationTestGateway();
      await _pump(
        tester,
        observation: observation,
        libraries: <LocalLibrary>[
          _library(
            libraryId: 'local-comic',
            kind: 'local',
            catalogKind: 'comic',
            name: '本地漫画库',
          ),
          _library(
            libraryId: 'remote-comic',
            kind: 'remote',
            catalogKind: 'comic',
            name: '远程漫画库',
          ),
          _library(
            libraryId: 'local-images',
            kind: 'local',
            catalogKind: 'image_set',
            name: '本地图集库',
          ),
          _library(
            libraryId: 'remote-images',
            kind: 'remote',
            catalogKind: 'image_set',
            name: '远程图集库',
          ),
        ],
      );
      final AppLocalizations l10n = AppLocalizations.of(
        tester.element(find.byType(MediaPage)),
      );

      await tester.scrollUntilVisible(
        find.text(l10n.mediaCheckAction),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(l10n.mediaCheckAction));
      await tester.pumpAndSettle();

      expect(
        observation.checkedLibraries,
        unorderedEquals(<String>['local-comic', 'remote-comic', 'local-images']),
      );
      expect(observation.checkedLibraries, isNot(contains('remote-images')));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
