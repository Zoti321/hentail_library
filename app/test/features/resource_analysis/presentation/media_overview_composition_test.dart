import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/image_set_library/public.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/library_admin/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/features/resource_analysis/presentation/media_analysis_section.dart';
import 'package:hentai_library/features/resource_analysis/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/public/widgets.dart';
import 'package:hentai_library/features/resource_metadata/public/providers.dart';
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
  Size size = const Size(1200, 1400),
  double textScale = 1,
  Locale locale = const Locale('zh'),
  Brightness brightness = Brightness.light,
}) async {
  configureTestView(tester, size);
  await pumpLocalizedApp(
    tester,
    locale: locale,
    theme: buildAppTheme(brightness),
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
        () => _Libraries(
          libraries ?? const <LocalLibrary>[_Libraries._localComic],
        ),
      ),
      settingsProvider.overrideWith(() => FakeSettingsNotifier()),
    ],
    home: M3ETheme(
      data: buildAppM3eThemeData(brightness),
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: const MediaPage(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Media overview composes analysis, writeback, and comic trash; Image set blocks gated off',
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

      expect(find.text(l10n.mediaAnalysisSection), findsNothing);
      expect(find.text(l10n.mediaObservationExplainer), findsNothing);
      expect(find.text(l10n.mediaCountExplainer), findsNothing);
      expect(find.text(l10n.mediaObservationCached), findsOneWidget);
      expect(find.text(l10n.mediaCheckAction), findsOneWidget);
      expect(find.text(l10n.mediaReconciliationSection), findsOneWidget);
      for (final label in [
        l10n.mediaCatalogEntryCount,
        l10n.mediaResourceCount,
        l10n.mediaFileCount,
        l10n.mediaImagePageCount,
        l10n.mediaCountHelp,
      ]) {
        expect(find.text(label), findsNothing);
      }

      expect(find.text(l10n.mediaWritingOverview), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(l10n.mediaLibrarySettings),
        400,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.byType(UnclassifiedMediaSummary), findsNothing);
      expect(find.text(l10n.mediaUnclassifiedSection), findsNothing);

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

      expect(find.byType(ImageSetTrashMediaSummary), findsNothing);
      expect(find.text(l10n.mediaImageSetTrashSection), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final config in [
    (
      size: const Size(1440, 1000),
      scale: 1.0,
      sideBySide: true,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
    (
      size: const Size(1024, 1000),
      scale: 1.5,
      sideBySide: true,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
    (
      size: const Size(1023, 1000),
      scale: 1.0,
      sideBySide: false,
      locale: const Locale('en'),
      brightness: Brightness.light,
    ),
    (
      size: const Size(1440, 1000),
      scale: 1.6,
      sideBySide: false,
      locale: const Locale('zh'),
      brightness: Brightness.dark,
    ),
    (
      size: const Size(390, 844),
      scale: 2.0,
      sideBySide: false,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
    (
      size: const Size(390, 844),
      scale: 1.0,
      sideBySide: false,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
  ]) {
    testWidgets(
      'resource overview layout follows available width and text scale: $config',
      (tester) async {
        final observation = ObservationTestGateway();
        await _pump(
          tester,
          observation: observation,
          size: config.size,
          textScale: config.scale,
          locale: config.locale,
          brightness: config.brightness,
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(MediaPage)),
        );
        final storage = tester.getTopLeft(find.text(l10n.mediaStorageSection));
        final check = tester.getTopLeft(
          find.text(l10n.mediaReconciliationSection),
        );
        for (final label in [
          l10n.mediaCatalogEntryCount,
          l10n.mediaResourceCount,
          l10n.mediaFileCount,
          l10n.mediaImagePageCount,
        ]) {
          expect(find.text(label), findsNothing);
        }
        if (config.sideBySide) {
          expect((storage.dy - check.dy).abs(), lessThan(2));
          expect(check.dx, greaterThan(storage.dx));
        } else {
          expect(check.dy, greaterThan(storage.dy));
          expect(check.dx, closeTo(storage.dx, 1));
        }
        expect(find.text(l10n.mediaResourceSizeUnknown(1)), findsWidgets);
        expect(observation.checkedLibraries, isEmpty);
        expect(find.byType(Scrollable), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text(l10n.mediaLibrarySettings),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'help is opt-in and can be collapsed without triggering a check',
    (tester) async {
      final observation = ObservationTestGateway();
      await _pump(tester, observation: observation);
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      expect(find.text(l10n.mediaCountExplainer), findsNothing);
      expect(find.text(l10n.mediaCountHelp), findsNothing);
      await tester.tap(find.text(l10n.mediaCheckHelp));
      await tester.pumpAndSettle();
      expect(find.text(l10n.mediaObservationExplainer), findsOneWidget);
      await tester.tap(find.text(l10n.mediaCheckHelp));
      await tester.pumpAndSettle();
      expect(find.text(l10n.mediaObservationExplainer), findsNothing);
      expect(observation.checkedLibraries, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'refresh keeps resource overview and scroll position on failure',
    (tester) async {
      final observation = _DelayedObservation();
      await _pump(tester, observation: observation);
      final context = tester.element(find.byType(MediaPage));
      final l10n = AppLocalizations.of(context);
      final container = ProviderScope.containerOf(context);
      final response = Completer<void>();
      final count = tester.element(find.text('2.00 KB'));
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      scroll.position.jumpTo(scroll.position.maxScrollExtent / 2);
      await tester.pumpAndSettle();
      final offset = scroll.position.pixels;
      observation.delay = response.future;
      container.invalidate(mediaAnalysisOverviewProvider(true));
      await tester.pump();
      expect(tester.element(find.text('2.00 KB')), same(count));
      observation.error = StateError('unavailable');
      response.complete();
      await tester.pumpAndSettle();
      expect(find.text(l10n.mediaAnalysisRefreshFailed), findsOneWidget);
      expect(find.text('2.00 KB'), findsOneWidget);
      expect(scroll.position.pixels, offset);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final config in [
    (size: const Size(1440, 1100), scale: 1.0),
    (size: const Size(390, 844), scale: 2.0),
  ]) {
    testWidgets(
      'storage supports long names and separates remote sizes: $config',
      (tester) async {
        const longName =
            'Archive library with a very long descriptive name for collected complete editions';
        final observation = ObservationTestGateway(
          volumes: const {
            '/local': VolumeSpace(
              volumeKey: 'Local archive volume with a long display name',
              mountPath: '/local',
              totalBytes: 1024 * 1024,
              availableBytes: 512 * 1024,
            ),
          },
        );
        await _pump(
          tester,
          observation: observation,
          size: config.size,
          textScale: config.scale,
          locale: const Locale('en'),
          libraries: [
            _library(
              libraryId: 'local',
              kind: 'local',
              catalogKind: 'comic',
              name: longName,
            ),
            _library(
              libraryId: 'remote',
              kind: 'remote',
              catalogKind: 'comic',
              name: 'Remote library',
            ),
          ],
        );
        final l10n = AppLocalizations.of(
          tester.element(find.byType(MediaPage)),
        );
        expect(find.text(l10n.mediaStorageRemoteLibraries), findsOneWidget);
        expect(find.text(longName), findsWidgets);
        await tester.scrollUntilVisible(
          find.text(longName).first,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('initial resource load failure retries without running a check', (
    tester,
  ) async {
    final observation = _DelayedObservation()
      ..error = StateError('unavailable');
    await _pump(tester, observation: observation);
    final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
    expect(find.text(l10n.shellLoadFailed), findsOneWidget);
    observation.error = null;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text('2.00 KB'), findsOneWidget);
    expect(observation.checkedLibraries, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'capacity retry preserves partial results and never checks resources',
    (tester) async {
      final observation = ObservationTestGateway(
        volumes: const {
          '/ready': VolumeSpace(
            volumeKey: 'D:',
            mountPath: '/ready',
            totalBytes: 1000,
            availableBytes: 400,
          ),
        },
      );
      await _pump(
        tester,
        observation: observation,
        libraries: [
          _library(
            libraryId: 'ready',
            kind: 'local',
            catalogKind: 'comic',
            name: 'Ready library',
          ),
          _library(
            libraryId: 'retry',
            kind: 'local',
            catalogKind: 'comic',
            name: 'Unavailable library',
          ),
          _library(
            libraryId: 'remote',
            kind: 'remote',
            catalogKind: 'comic',
            name: 'Remote library',
          ),
        ],
      );
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      expect(find.text(l10n.mediaStorageUnavailable), findsOneWidget);
      expect(find.text('Ready library'), findsWidgets);
      expect(find.text('Unavailable library'), findsWidgets);
      expect(find.text(l10n.mediaStorageRemoteLibraries), findsOneWidget);
      expect(find.text(l10n.mediaStorageTotal('1000 B')), findsOneWidget);
      observation.volumes = {
        ...observation.volumes,
        '/retry': const VolumeSpace(
          volumeKey: 'E:',
          mountPath: '/retry',
          totalBytes: 2000,
          availableBytes: 500,
        ),
      };
      await tester.ensureVisible(find.text(l10n.mediaStorageRetry));
      await tester.tap(find.text(l10n.mediaStorageRetry));
      await tester.pumpAndSettle();
      expect(find.text(l10n.mediaStorageUnavailable), findsNothing);
      expect(find.text(l10n.mediaStorageRetry), findsNothing);
      expect(find.text(l10n.mediaStorageTotal('1.95 KB')), findsOneWidget);
      expect(observation.checkedLibraries, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'overview carries per-library sizes and unknown counts without summing the global total',
    (tester) async {
      final observation = ObservationTestGateway(
        libraryAccounting: const {
          'lib': StorageAccountingSummary(
            catalogEntryCount: 1,
            resourceCount: 1,
            fileCount: 1,
            imagePageCount: 1,
            resourceTotalSizeKnown: 8192,
            resourceTotalSizeUnknownCount: 7,
          ),
          'remote': StorageAccountingSummary(
            catalogEntryCount: 1,
            resourceCount: 1,
            fileCount: 1,
            imagePageCount: 1,
            resourceTotalSizeKnown: 0,
            resourceTotalSizeUnknownCount: 3,
          ),
        },
      );
      await _pump(
        tester,
        observation: observation,
        libraries: [
          _Libraries._localComic,
          _library(
            libraryId: 'remote',
            kind: 'remote',
            catalogKind: 'comic',
            name: 'Unknown remote library',
          ),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MediaPage)),
      );
      final overview = container
          .read(mediaAnalysisOverviewProvider(true))
          .requireValue;
      expect(overview.accounting.resourceTotalSizeKnown, 2048);
      expect(overview.unavailableLibraries.single.resourceTotalSizeKnown, 8192);
      expect(
        overview.unavailableLibraries.single.resourceTotalSizeUnknownCount,
        7,
      );
      expect(overview.remoteLibraries.single.resourceTotalSizeKnown, 0);
      expect(overview.remoteLibraries.single.resourceTotalSizeUnknownCount, 3);
      expect(observation.checkedLibraries, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Check only probes analysis-scope libraries', (
    WidgetTester tester,
  ) async {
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
  });
}

class _DelayedObservation extends ObservationTestGateway {
  Future<void>? delay;
  Object? error;

  @override
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  }) async {
    await delay;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return super.storageAccounting(showR18: showR18, libraryId: libraryId);
  }
}
