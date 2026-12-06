import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/image_set_library/public.dart';
import 'package:hentai_library/features/resource_analysis/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/public/widgets.dart';
import 'package:hentai_library/features/resource_metadata/public/providers.dart';
import 'package:hentai_library/features/resource_metadata/public/widgets.dart';
import 'package:hentai_library/features/library_admin/public/providers.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../support/fakes/observation_test_gateway.dart';
import '../../../support/fakes/resource_metadata_test_gateway.dart';
import '../../../support/fakes/settings_test_fakes.dart';
import '../../../support/pump_localized_app.dart';

class _TrashRepo implements ComicTrashRepository {
  @override
  Future<TrashedComicCounts> countTrashed() async =>
      (total: 0, local: 0, remote: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnclassifiedPort implements UnclassifiedResourcesPort {
  @override
  Future<UnclassifiedResourcesSummary> summarize({
    required String libraryId,
  }) async => UnclassifiedResourcesSummary(
    libraryId: libraryId,
    total: 0,
    rootCount: 0,
    underSetCount: 0,
  );
}

class _ImageSetTrashPort implements ImageSetTrashPort {
  @override
  Future<TrashedImageSetCounts> countTrashed() async =>
      (total: 0, local: 0, remote: 0);
}

class _Navigator implements AppNavigator {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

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
      (
        libraryId: 'remote',
        kind: 'remote',
        catalogKind: 'comic',
        rootPath: 'https://example.test',
        name: 'Remote library',
        enabledResourceFormatCategories: [],
        username: '',
        allowHttp: false,
        scanOnStartup: false,
        scanInterval: ScanInterval.disabled,
        pinned: false,
        sidebarOrder: 1,
      ),
    ],
  );
}

Future<void> _pump(
  WidgetTester tester,
  ResourceMetadataTestGateway gateway, {
  Locale locale = const Locale('zh'),
  ThemeData? theme,
  double textScale = 1,
}) async {
  await pumpLocalizedApp(
    tester,
    locale: locale,
    theme: theme,
    overrides: <Override>[
      ...domainEventBusOverrides(),
      writebackGatewayProvider.overrideWithValue(gateway),
      observationGatewayProvider.overrideWithValue(ObservationTestGateway()),
      comicTrashRepositoryProvider.overrideWithValue(_TrashRepo()),
      unclassifiedResourcesPortProvider.overrideWithValue(_UnclassifiedPort()),
      imageSetTrashPortProvider.overrideWithValue(_ImageSetTrashPort()),
      appNavigatorProvider.overrideWithValue(_Navigator()),
      librariesProvider.overrideWith(_Libraries.new),
      settingsProvider.overrideWith(() => FakeSettingsNotifier()),
    ],
    home: M3ETheme(
      data: buildAppM3eThemeData(theme?.brightness ?? Brightness.light),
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
    'overview shows aggregate counts and local library controls only',
    (tester) async {
      configureTestView(tester, const Size(1200, 1100));
      final gateway = ResourceMetadataTestGateway();
      await _pump(tester, gateway);
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      expect(find.byType(PageHeaderBackButton), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(l10n.mediaWritingOverview),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('71%'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(find.text(l10n.mediaWritingOverview), findsOneWidget);
      expect(find.text(l10n.mediaWritingIntro), findsOneWidget);
      expect(find.text(l10n.mediaLibrarySettings), findsOneWidget);
      final writebackSection = find.ancestor(
        of: find.text(l10n.mediaWritingOverview),
        matching: find.byType(SettingsSection),
      );
      expect(
        find.descendant(
          of: writebackSection,
          matching: find.text(l10n.mediaLibrarySettings),
        ),
        findsOneWidget,
      );
      expect(
        find.text(l10n.mediaWritingCompletedOf('12', '17')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byType(WritebackSetting),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(WritebackSetting), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(WritebackSetting),
          matching: find.text('Remote library'),
        ),
        findsNothing,
      );
      expect(find.byType(DropdownButton<String>), findsNothing);
      expect(find.byType(ListTile), findsNothing);
      expect(gateway.processed, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('periodic refresh retains visible content while awaiting IO', (
    tester,
  ) async {
    final gateway = ResourceMetadataTestGateway();
    await _pump(tester, gateway);
    await tester.scrollUntilVisible(
      find.text('71%'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final card = find.text('71%');
    final element = tester.element(card);
    final response = Completer<void>();
    gateway.queryDelay = response.future;
    final reads = gateway.enabledReads;
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('71%'), findsOneWidget);
    expect(tester.element(card), same(element));
    expect(gateway.enabledReads, reads);
    response.complete();
    await tester.pumpAndSettle();
    expect(find.text('71%'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final state in [
    (
      name: 'no local libraries',
      summary: (
        total: 0,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 0,
        enabledLibraries: 0,
      ),
      message: (AppLocalizations l10n) => l10n.mediaWritingNoLocalLibraries,
    ),
    (
      name: 'no resources',
      summary: (
        total: 0,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 2,
        enabledLibraries: 1,
      ),
      message: (AppLocalizations l10n) => l10n.mediaWritingNoResources,
    ),
    (
      name: 'all libraries disabled',
      summary: (
        total: 8,
        disabled: 8,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 2,
        enabledLibraries: 0,
      ),
      message: (AppLocalizations l10n) => l10n.mediaWritingAllDisabled,
    ),
    (
      name: 'all resources unsupported',
      summary: (
        total: 8,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 8,
        localLibraries: 2,
        enabledLibraries: 2,
      ),
      message: (AppLocalizations l10n) => l10n.mediaWritingAllUnsupported,
    ),
  ]) {
    testWidgets('overview explains $state.name', (tester) async {
      final gateway = ResourceMetadataTestGateway()..summary = state.summary;
      await _pump(tester, gateway);
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      expect(find.text('—'), findsOneWidget);
      expect(find.text(state.message(l10n)), findsOneWidget);
      expect(find.text(l10n.mediaWritingNoWritableResources), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'revision reload retains content and failed refresh keeps last counts',
    (tester) async {
      final gateway = ResourceMetadataTestGateway();
      await _pump(tester, gateway);
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      await tester.scrollUntilVisible(
        find.text('71%'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      final response = Completer<void>();
      gateway.queryDelay = response.future;
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(MediaPage)),
      );
      scope.read(writebackRevisionProvider.notifier).changed();
      await tester.pump();
      expect(find.text('71%'), findsOneWidget);
      gateway.queryError = StateError('unavailable');
      response.complete();
      await tester.pumpAndSettle();
      expect(find.text('71%'), findsOneWidget);
      expect(find.text(l10n.mediaRefreshFailed), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'initial failure can retry the read without processing resources',
    (tester) async {
      final gateway = ResourceMetadataTestGateway()
        ..queryError = StateError('unavailable');
      await _pump(tester, gateway);
      final l10n = AppLocalizations.of(tester.element(find.byType(MediaPage)));
      expect(find.text(l10n.shellLoadFailed), findsOneWidget);
      gateway.queryError = null;
      await tester.tap(find.text(l10n.commonRetry));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('71%'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('71%'), findsOneWidget);
      expect(gateway.processed, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'overview polling pauses in background and stops after disposal',
    (tester) async {
      final gateway = ResourceMetadataTestGateway();
      await _pump(tester, gateway);
      final initial = gateway.queries.length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(gateway.queries, hasLength(initial));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(gateway.queries.length, greaterThan(initial));
      final afterResume = gateway.queries.length;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
      expect(gateway.queries, hasLength(afterResume));
    },
  );

  for (final config in [
    (
      size: const Size(390, 844),
      scale: 1.0,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
    (
      size: const Size(390, 844),
      scale: 2.0,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
    (
      size: const Size(1440, 1000),
      scale: 1.0,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
  ]) {
    testWidgets('overview adapts to $config without overflow', (tester) async {
      configureTestView(tester, config.size);
      await _pump(
        tester,
        ResourceMetadataTestGateway(),
        locale: config.locale,
        theme: buildAppTheme(config.brightness),
        textScale: config.scale,
      );
      await tester.scrollUntilVisible(
        find.text('71%'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('71%'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byType(WritebackSetting),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(WritebackSetting), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'automatic lifecycle notifies once per batch and stops after disposal',
    (tester) async {
      final gateway = ResourceMetadataTestGateway()..remainingJobs = 3;
      await pumpLocalizedApp(
        tester,
        overrides: [writebackGatewayProvider.overrideWithValue(gateway)],
        home: const WritebackLifecycle(child: SizedBox.shrink()),
      );
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(WritebackLifecycle)),
      );
      final revision = scope.read(writebackRevisionProvider);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(gateway.processed, 4);
      expect(scope.read(writebackRevisionProvider), revision + 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 5));
      expect(gateway.processed, 4);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(gateway.processed, 5);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
      expect(gateway.processed, 5);
    },
  );

  testWidgets(
    'opt in needs affirmative explanation and shares the persisted setting',
    (tester) async {
      final gateway = ResourceMetadataTestGateway();
      await pumpLocalizedApp(
        tester,
        overrides: [writebackGatewayProvider.overrideWithValue(gateway)],
        home: const Scaffold(body: WritebackSetting(libraryId: 'lib')),
      );
      await tester.pumpAndSettle();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(WritebackSetting)),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text(l10n.writebackConfirmTitle), findsOneWidget);
      expect(gateway.enabled['lib'], isNull);
      await tester.tap(find.text(l10n.writebackEnable));
      await tester.pumpAndSettle();
      expect(gateway.enabled['lib'], isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    },
  );
}
