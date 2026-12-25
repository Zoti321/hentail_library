import 'dart:async';

import 'package:eromi/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_page.dart';
import 'package:eromi/l10n/app_localizations_zh.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:go_router/go_router.dart';
import 'package:eromi/shared/application/contracts/app_navigator.dart';
import 'package:eromi/shared/application/product_ui_flags.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:eromi/features/bootstrap/presentation/views/routing/app_router.dart';
import 'package:eromi/features/image_set_library/domain/image_set.dart';
import 'package:eromi/features/image_set_library/domain/image_set_browse_preferences_repository.dart';
import 'package:eromi/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:eromi/shared/domain/models/value_objects/page_request.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_library_page.dart';
import 'package:eromi/features/library_admin/public/contracts.dart';
import 'package:eromi/features/library_admin/public/providers/library_admin_state_providers.dart';

import '../../../../../support/fakes/library_keyword_catalogs.dart';
import '../../../../../support/pump_localized_app.dart';

class _Navigator implements AppNavigator {
  bool wentHome = false;
  @override
  void goHome() => wentHome = true;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryPrefs implements ImageSetBrowsePreferencesRepository {
  @override
  Future<ImageSetBrowsePreferences> load(String libraryId) async =>
      ImageSetBrowsePreferences.defaults;

  @override
  Future<void> reset(String libraryId) async {}

  @override
  Future<void> migrateLegacy(Iterable<String> libraryIds) async {}

  @override
  Future<void> save(
    String libraryId,
    ImageSetBrowsePreferences preferences,
  ) async {}
}

const LocalLibrary _imageSetLibrary = (
  libraryId: 'img-1',
  kind: 'local',
  catalogKind: 'image_set',
  rootPath: r'D:\images',
  name: 'Gallery',
  enabledResourceFormatCategories: [],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);

LocalLibrary _comic(String id, {String? name}) => (
  libraryId: id,
  kind: 'local',
  catalogKind: 'comic',
  rootPath: '/${name ?? id}',
  name: name ?? 'Library $id',
  enabledResourceFormatCategories: const [],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);

Override _libraries({String? name}) => librariesStateProvider.overrideWithValue(
  AsyncData(
    LibrariesState(
      libraries: [
        _comic('a', name: name),
        _comic('b'),
        _comic('empty'),
        _imageSetLibrary,
      ],
    ),
  ),
);

List<Override> _overrides(
  _Navigator navigator,
  List<(String, ImageSetBrowsePreferences)> images,
) => [
  appNavigatorProvider.overrideWithValue(navigator),
  libraryRevisionStateProvider.overrideWithValue(const LibraryRevisionState()),
  librarySyncStateProvider.overrideWithValue((
    running: false,
    cancelled: false,
    targetLibraryId: null,
    error: null,
    progress: null,
  )),
  imageSetListQueryProvider.overrideWithValue(
    (String libraryId) async => const <ImageSet>[],
  ),
  imageSetBrowsePreferencesRepositoryProvider.overrideWithValue(_MemoryPrefs()),
  imageSetCatalogPageQueryProvider.overrideWithValue(({
    required String libraryId,
    required PageRequest request,
    required ImageSetBrowsePreferences preferences,
  }) async {
    images.add((libraryId, preferences));
    return const PagedImageSetCatalog(
      items: <ImageSetCatalogItem>[],
      totalCount: 0,
      page: 1,
      pageSize: 20,
    );
  }),
];

class _Session {
  _Session(this.tester);
  final WidgetTester tester;
  final catalogs = KeywordCatalogs();
  final navigator = _Navigator();
  final images = <(String, ImageSetBrowsePreferences)>[];
  late final overrides = [
    ..._overrides(navigator, images),
    ...catalogs.overrides,
  ];
  late final container = ProviderContainer.test(
    overrides: [_libraries(), ...overrides],
  );
  final router = GoRouter(
    initialLocation: '/libraries/a',
    routes: [
      GoRoute(
        path: '/home',
        pageBuilder: (_, state) => const NoTransitionPage(child: Text('Home')),
      ),
      GoRoute(
        path: '/libraries/:id',
        pageBuilder: (_, state) => NoTransitionPage(
          key: state.pageKey,
          child: Scaffold(
            body: LibraryBrowsePage(libraryId: state.pathParameters['id']!),
          ),
        ),
      ),
    ],
  );

  Future<void> start() async {
    addTearDown(router.dispose);
    configureTestView(tester, const Size(1000, 800));
    final config = localizedTestAppConfig();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          locale: config.locale,
          localizationsDelegates: config.delegates,
          supportedLocales: config.locales,
          theme: buildAppTheme(Brightness.light),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> visit(
    String id, {
    String? comics,
    String? series,
    bool settle = true,
  }) async {
    catalogs.comics.clear();
    catalogs.series.clear();
    router.go('/libraries/$id');
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }
    void check(List<(String?, String?, int)> requests, String? query) {
      final destination = requests.where((entry) => entry.$1 == id);
      expect(destination, isNotEmpty, reason: '$requests');
      expect(destination, everyElement((id, query, 1)));
    }

    check(catalogs.comics, comics);
    check(catalogs.series, series);
  }

  void field(String expected) => expect(
    tester.widget<EditableText>(find.byType(EditableText)).controller.text,
    expected,
  );
  Future<void> search(String value) async {
    await tester.enterText(find.byType(EditableText), value);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    field(value);
  }

  Future<void> tap(String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }
}

void main() {
  final labels = AppLocalizationsZh();
  testWidgets(
    'session keywords follow both tabs, counts, empty states and Home',
    (tester) async {
      final session = _Session(tester);
      await session.start();
      final page = tester.state(find.byType(LibraryPage));
      await session.search('alpha');
      expect(session.catalogs.comics.last, ('a', 'alpha', 1));
      expect(find.text(labels.filterResultCount(1)), findsOneWidget);
      await session.tap(labels.libraryTabSeries);
      session.field('');
      await session.search('missing');
      expect(session.catalogs.series.last, ('a', 'missing', 1));
      expect(find.text(labels.libraryNoMatchTitle), findsOneWidget);
      expect(find.text(labels.filterResultCount(0)), findsOneWidget);
      await session.visit('b');
      expect(tester.state(find.byType(LibraryPage)), same(page));
      session.field('');
      expect(find.text('Series b all'), findsOneWidget);
      expect(find.text(labels.librarySeriesCount(1)), findsOneWidget);
      expect(find.text(labels.libraryNoMatchTitle), findsNothing);
      await session.search('second');
      await session.tap(labels.libraryTabComics);
      session.field('');
      expect(find.text('Comic b all'), findsOneWidget);
      await session.search('beta');
      await session.visit('a', comics: 'alpha', series: 'missing');
      session.field('alpha');
      expect(find.text('Comic a alpha'), findsOneWidget);
      await session.tap(labels.libraryTabSeries);
      session.field('missing');
      await session.tap(labels.libraryClearSearchTerm);
      session.field('');
      expect(session.catalogs.series.last, ('a', null, 1));
      expect(find.text('Series a all'), findsOneWidget);
      session.router.go('/home');
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      session.container.updateOverrides([
        _libraries(name: 'Moved'),
        ...session.overrides,
      ]);
      await session.visit('b', comics: 'beta', series: 'second');
      session.field('second');
      await session.tap(labels.libraryTabComics);
      session.field('beta');
      await session.visit('a', comics: 'alpha');
      session.field('alpha');
      expect(find.text('Moved'), findsOneWidget);
      await session.visit('empty');
      session.field('');
      expect(find.text(labels.comicCount(0)), findsOneWidget);
      expect(find.text(labels.libraryEmptyTitle), findsOneWidget);
      expect(find.text(labels.libraryNoMatchTitle), findsNothing);
    },
  );

  testWidgets(
    'session keywords reject drafts, pending debounce and late B pages on rapid return',
    (tester) async {
      final session = _Session(tester);
      await session.start();
      await tester.enterText(find.byType(EditableText), 'draft');
      session.container
          .read(libraryPageFacadeProvider.notifier)
          .setKeyword('pending');
      await session.visit('b', settle: false);
      session.field('');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      session.field('');
      expect(session.catalogs.comics, everyElement(('b', null, 1)));
      await session.visit('a');
      await session.search('alpha');
      await session.tap(labels.libraryTabSeries);
      await session.search('missing');
      session.catalogs.pendingB = Completer<void>();
      await session.visit('b', settle: false);
      session.field('');
      await session.visit('a', comics: 'alpha', series: 'missing');
      session.catalogs.pendingB!.complete();
      await tester.pumpAndSettle();
      session.field('missing');
      expect(find.text(labels.libraryNoMatchTitle), findsOneWidget);
      expect(find.text(labels.filterResultCount(0)), findsOneWidget);
      await session.tap(labels.libraryTabComics);
      session.field('alpha');
      expect(find.text('Comic a alpha'), findsOneWidget);
      expect(find.text('Comic b all'), findsNothing);
    },
  );

  testWidgets(
    'session keyword reset stays on one tab even with identical searches',
    (tester) async {
      final session = _Session(tester);
      await session.start();
      await session.search('same');
      await session.tap(labels.libraryTabSeries);
      await session.search('first');
      await session.tap(labels.libraryTabComics);
      await session.visit('b');
      await session.search('same');
      await tester.enterText(find.byType(EditableText), 'draft');
      await session.visit('a', comics: 'same', series: 'first');
      session.field('same');
      await session.container
          .read(libraryPageFacadeProvider.notifier)
          .resetFilters(clearKeyword: true);
      await tester.pumpAndSettle();
      session.field('');
      expect(session.catalogs.comics.last, ('a', null, 1));
      await session.visit('b', comics: 'same');
      session.field('same');
      await session.visit('a', series: 'first');
      await session.tap(labels.libraryTabSeries);
      session.field('first');
      expect(find.text('Series a first'), findsOneWidget);
    },
  );

  testWidgets('session keywords stay out of Image set navigation', (
    tester,
  ) async {
    final session = _Session(tester);
    await session.start();
    await session.search('alpha');
    await session.tap(labels.libraryTabSeries);
    await session.search('first');
    session.router.go('/libraries/img-1');
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPage), findsNothing);
    if (!kImageSetLibraryUiEnabled) {
      expect(session.navigator.wentHome, isTrue);
      expect(session.images, isEmpty);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: session.container,
          child: buildLocalizedTestMaterialApp(
            home: const ImageSetLibraryPage(
              libraryId: 'img-1',
              displayName: 'Gallery',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
    expect(session.images.first, ('img-1', ImageSetBrowsePreferences.defaults));
    expect(find.text('alpha'), findsNothing);
    expect(find.text('first'), findsNothing);
    expect(find.text('Gallery'), findsOneWidget);
  });

  testWidgets(
    'image set library respects the product gate and never opens comic browse',
    (WidgetTester tester) async {
      final navigator = _Navigator();
      final overrides = [_libraries(), ..._overrides(navigator, [])];
      Widget app(Widget home) => ProviderScope(
        overrides: overrides,
        child: buildLocalizedTestMaterialApp(home: home),
      );

      await tester.pumpWidget(app(const LibraryBrowsePage(libraryId: 'img-1')));
      await tester.pumpAndSettle();

      if (!kImageSetLibraryUiEnabled) {
        expect(navigator.wentHome, isTrue);
        expect(find.byType(ImageSetLibraryPage), findsNothing);
        return;
      }
      expect(find.byType(ImageSetLibraryPage), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('暂无图集。同步后将显示库中发现的图集。'), findsOneWidget);

      await tester.pumpWidget(app(const SizedBox()));
      await tester.pump();
    },
  );
}
