import 'dart:async';

import 'package:eromi/shared/presentation/providers/library_reorder_providers.dart';
import 'package:eromi/features/series/presentation/widgets/series_card_actions.dart';

import 'package:eromi/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:eromi/features/series/public/library_series_browse_rules.dart';

import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/l10n/app_localizations_zh.dart';
import 'package:eromi/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/browse_view_object_mappers.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:eromi/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_page.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_overflow_entries.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:eromi/shared/ui/catalog/selection/library_selection_header.dart';
import 'package:eromi/features/library_browse/presentation/browse/patterns/library/library_page_header.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/presentation/providers/comic_cover_providers.dart';
import 'package:eromi/features/series/presentation/providers/series_cover_providers.dart';
import 'package:eromi/features/comic/public/comic.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/domain/thumbnail/series_cover_source.dart';
import 'package:eromi/shared/ui/models/comic_cover_state.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/features/publication_date_recognition/public.dart';

import '../../../../../../support/fakes/library_keyword_catalogs.dart';
import '../../../../../../support/pump_localized_app.dart';
import '../../../../../../support/recognition_dialog_fixtures.dart'
    show FakeRecognitionGateway;

class _ScopeRecognitionGateway extends FakeRecognitionGateway {
  final libraryIds = <String>[];
  @override
  Future<RecognitionReport> start({
    required String libraryId,
    List<String>? comicIds,
    required int trailingPages,
    required bool requireConfirmation,
  }) {
    libraryIds.add(libraryId);
    return super.start(
      libraryId: libraryId,
      comicIds: comicIds,
      trailingPages: trailingPages,
      requireConfirmation: requireConfirmation,
    );
  }
}

Comic _comic(String id, String title) {
  final DateTime now = DateTime.utc(2026, 1, 1);
  return Comic.restore(
    comicId: id,
    path: '/$id',
    resourceType: ResourceType.zip,
    resourceSize: 1,
    createdAt: now,
    lastUpdatedAt: now,
    title: title,
    pageCount: 1,
  );
}

ComicBrowseViewObject _comicViewObject(String id, String title) {
  return comicBrowseViewObjectFromComic(_comic(id, title));
}

SeriesBrowseViewObject _seriesViewObject(String id, String name) {
  return (id: id, name: name, volumeCount: 0, searchSnippet: null);
}

LibraryPagination _onePage(int count) => LibraryPagination(
  page: 1,
  totalPages: 1,
  totalCount: count,
  isLoading: false,
);

class _NoCoverComicCover extends ComicCover {
  @override
  ComicCoverState build(String comicId) => const ComicCoverNoCover();
}

class _FakeFacade extends LibraryPageFacadeNotifier {
  _FakeFacade(this._state);

  final LibraryPageFacadeState _state;

  @override
  LibraryPageFacadeState build() => _state;
}

class _FixedComicsCatalog extends LibraryComicsCatalogController {
  _FixedComicsCatalog(this._state, this.beforeLoad);
  final Future<void> Function()? beforeLoad;

  final LibraryComicsCatalogState _state;

  @override
  Future<LibraryComicsCatalogState> build() async {
    final keyword = ref.watch(
      libraryQueryIntentProvider.select((intent) => intent.comicKeyword),
    );
    if (keyword.isNotEmpty) {
      if (beforeLoad != null) await beforeLoad!();
      return LibraryComicsCatalogState(
        items: const [],
        pagination: _onePage(0),
        filterQuery: keyword,
      );
    }
    if (beforeLoad != null) await beforeLoad!();
    return _state;
  }
}

class _FixedSeriesCatalog extends LibrarySeriesCatalogController {
  _FixedSeriesCatalog(this._state, this.beforeLoad, this.readRevision);
  final int Function()? readRevision;
  final Future<void> Function()? beforeLoad;

  final LibrarySeriesCatalogState _state;

  @override
  Future<LibrarySeriesCatalogState> build() async {
    final keyword = ref.watch(
      libraryQueryIntentProvider.select((intent) => intent.seriesKeyword),
    );
    if (keyword.isNotEmpty) {
      if (beforeLoad != null) await beforeLoad!();
      return LibrarySeriesCatalogState(
        items: const [],
        pagination: _onePage(0),
        filterQuery: keyword,
      );
    }
    final revision = readRevision?.call();
    if (beforeLoad != null) await beforeLoad!();
    if (revision == null) return _state;
    return LibrarySeriesCatalogState(
      items: _state.items,
      pagination: _state.pagination,
      filterQuery: keyword,
      revision: revision,
    );
  }
}

const LocalLibrary _libraryA = (
  libraryId: 'lib-a',
  kind: 'local',
  catalogKind: 'comic',
  rootPath: '/a',
  name: 'Library A',
  enabledResourceFormatCategories: <ResourceFormatCategory>[],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: true,
  sidebarOrder: 0,
);

final AsyncValue<LibrariesState> _currentLibrary = AsyncData(
  LibrariesState(libraries: <LocalLibrary>[_libraryA]),
);

LibraryPageFacadeState _facade(LibraryDisplayTarget target) {
  return (
    displayTarget: target,
    keyword: '',
    isFilterSortCustomized: false,
    comicsPage: 1,
    seriesPage: 1,
    comicsPageSize: 40,
    seriesPageSize: 40,
  );
}

class _FixedCatalogSelection extends CatalogSelectionNotifier {
  _FixedCatalogSelection(this._state);

  final CatalogSelectionState _state;

  @override
  CatalogSelectionState build() => _state;
}

class _ScanCommands extends Fake implements LibraryManagementCommands {
  final requests = <(String, ScanMode)>[];
  @override
  Future<void> scanLibrary(
    BuildContext context,
    String libraryId, {
    ScanMode mode = ScanMode.incremental,
    bool navigate = false,
  }) async {
    requests.add((libraryId, mode));
  }
}

Future<void> _pumpLibraryPage(
  WidgetTester tester, {
  required LibraryDisplayTarget target,
  required List<ComicBrowseViewObject> comics,
  List<SeriesBrowseViewObject> series = const <SeriesBrowseViewObject>[],
  CatalogSelectionState? selection,
  String? syncTarget,
  VoidCallback? onCancel,
  LibraryManagementCommands? management,
  Future<void> Function()? beforeComics,
  Future<void> Function()? beforeSeries,
  int Function()? randomSeriesRevision,
  double width = 900,
  PublicationRecognitionGateway? recognitionGateway,
}) async {
  configureTestView(tester, Size(width, 800));

  final List<Override> coverOverrides = <Override>[
    for (final ComicBrowseViewObject comic in comics)
      comicCoverProvider(comic.comicId).overrideWith(_NoCoverComicCover.new),
    for (final SeriesBrowseViewObject s in series)
      seriesCoverSourceProvider(s.id)
          .overrideWith((Ref ref) async => const SeriesCoverMissing()),
  ];

  await pumpLocalizedApp(
    tester,
    home: const Scaffold(body: LibraryPage()),
    overrides: <Override>[
      if (recognitionGateway != null) ...[
        exitLibraryReorderCommandProvider.overrideWithValue(() {}),
        libraryReorderActiveStateProvider.overrideWithValue(false),
        publicationRecognitionGatewayProvider.overrideWithValue(
          recognitionGateway,
        ),
      ],
      libraryPageFacadeProvider.overrideWith(
        () => _FakeFacade(_facade(target)),
      ),
      libraryComicsCatalogControllerProvider.overrideWith(
        () => _FixedComicsCatalog(
          LibraryComicsCatalogState(
            items: comics,
            pagination: _onePage(comics.length),
            filterQuery: '',
          ),
          beforeComics,
        ),
      ),
      librarySeriesCatalogControllerProvider.overrideWith(
        () => _FixedSeriesCatalog(
          LibrarySeriesCatalogState(
            items: series,
            pagination: _onePage(series.length),
            filterQuery: '',
          ),
          beforeSeries,
          randomSeriesRevision,
        ),
      ),
      if (randomSeriesRevision != null) ...[
        libraryRevisionStateProvider.overrideWithValue(
          const LibraryRevisionState(revision: 2, hasReceivedFirstEmit: true),
        ),
        librarySeriesTabSortOptionProvider.overrideWithValue(
          const LibrarySeriesSortOption(field: LibrarySeriesSortField.random),
        ),
      ],
      librariesStateProvider.overrideWithValue(_currentLibrary),
      browseLibraryIdProvider.overrideWithValue('lib-a'),
      if (management != null)
        libraryManagementCommandsProvider.overrideWithValue(management),
      if (onCancel != null)
        cancelLibraryScanCommandProvider.overrideWithValue(onCancel),
      librarySyncStateProvider.overrideWithValue((
        running: syncTarget != null,
        cancelled: false,
        error: null,
        progress: null,
        targetLibraryId: syncTarget,
      )),
      if (selection != null)
        catalogSelectionProvider.overrideWith(
          () => _FixedCatalogSelection(selection),
        ),
      ...coverOverrides,
    ],
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('session keyword survives page remount without a scope change', (
    tester,
  ) async {
    final catalogs = KeywordCatalogs();
    final container = ProviderContainer.test(
      overrides: [
        ...catalogs.overrides,
        librariesStateProvider.overrideWithValue(_currentLibrary),
        libraryRevisionStateProvider.overrideWithValue(
          const LibraryRevisionState(),
        ),
        librarySyncStateProvider.overrideWithValue((
          running: false,
          cancelled: false,
          error: null,
          progress: null,
          targetLibraryId: null,
        )),
      ],
    );
    container.read(browseLibraryIdProvider.notifier).claim('lib-a');
    Future<void> mount(Key key) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: buildLocalizedTestMaterialApp(
            home: Scaffold(body: LibraryPage(key: key)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await mount(const ValueKey(1));
    await tester.enterText(find.byType(EditableText), ' alpha ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(catalogs.comics.last, ('lib-a', 'alpha', 1));
    await tester.enterText(find.byType(EditableText), 'unsubmitted');
    await mount(const ValueKey(2));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'alpha',
    );
    expect(find.text('Comic lib-a alpha'), findsOneWidget);
    expect(catalogs.comics.last, ('lib-a', 'alpha', 1));
  });

  testWidgets('Ctrl+F focuses the active library search and preserves text', (
    tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: [_comicViewObject('c1', 'Alpha')],
    );
    await tester.pumpAndSettle();
    final field = find.byType(EditableText).first;
    await tester.enterText(field, 'pending query');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    final editor = tester.widget<EditableText>(field);
    expect(editor.focusNode.hasFocus, isTrue);
    expect(editor.controller.text, 'pending query');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  final AppLocalizationsZh l10n = AppLocalizationsZh();

  testWidgets('production Library menu opens whole-library recognition scope', (
    tester,
  ) async {
    final gateway = _ScopeRecognitionGateway();
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: [_comicViewObject('c1', 'Comic one')],
      recognitionGateway: gateway,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.publicationRecognitionTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.publicationRecognitionStart));
    await tester.pumpAndSettle();
    expect(gateway.libraryIds, ['lib-a']);
    expect(
      gateway.starts.single.ids,
      isNull,
      reason: 'Whole Library, not only visible page',
    );
    expect(gateway.starts.single.confirm, isTrue);
    expect(gateway.starts.single.pages, 10);
    await tester.tap(find.byTooltip(l10n.commonClose));
    await tester.pumpAndSettle();
    expect(find.byType(PublicationDateRecognitionDialog), findsNothing);
    expect(find.byType(LibraryPage), findsOneWidget);
  });

  testWidgets(
    'production multi-select freezes selected IDs and exits after recognition closes',
    (tester) async {
      final gateway = _ScopeRecognitionGateway();
      await _pumpLibraryPage(
        tester,
        target: LibraryDisplayTarget.comics,
        comics: [
          _comicViewObject('c1', 'Comic one'),
          _comicViewObject('c2', 'Comic two'),
        ],
        recognitionGateway: gateway,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.catalogSelectionEnter));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.document_scanner_outlined),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text(l10n.catalogSelectionSelectPage));
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(LibraryPage)),
        listen: false,
      );
      expect(scope.read(catalogSelectionProvider).selectedIds, {'c1', 'c2'});
      await tester.tap(find.byTooltip(l10n.publicationRecognitionTitle));
      await tester.pumpAndSettle();
      scope.read(catalogSelectionProvider.notifier).clearSelection();
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.publicationRecognitionStart));
      await tester.pumpAndSettle();
      expect(gateway.libraryIds, ['lib-a']);
      expect(gateway.starts.single.ids, unorderedEquals(['c1', 'c2']));
      expect(gateway.starts.single.confirm, isTrue);
      await tester.tap(find.byTooltip(l10n.commonClose));
      await tester.pumpAndSettle();
      expect(scope.read(catalogSelectionProvider).active, isFalse);
      expect(scope.read(catalogSelectionProvider).selectedIds, isEmpty);
      expect(find.byType(LibrarySelectionHeader), findsNothing);
    },
  );

  for (final target in LibraryDisplayTarget.values) {
    testWidgets(
      '$target load failure has no false count and retries in place',
      (tester) async {
        var fails = true;
        Future<void> load() async {
          if (fails) throw StateError('unavailable');
        }

        final comics = target == LibraryDisplayTarget.comics;
        await _pumpLibraryPage(
          tester,
          target: target,
          width: comics ? 390 : 1200,
          beforeComics: comics ? load : null,
          beforeSeries: comics ? null : load,
          comics: [_comicViewObject('a', 'Comic A')],
          series: [_seriesViewObject('s', 'Series A')],
        );
        await tester.pump();
        expect(
          find.text(comics ? l10n.comicCount(0) : l10n.librarySeriesCount(0)),
          findsNothing,
        );
        expect(find.text(comics ? '漫画列表加载失败' : '系列列表加载失败'), findsOneWidget);
        fails = false;
        await tester.tap(find.text(l10n.commonRetry));
        await tester.pumpAndSettle();
        expect(find.text(comics ? 'Comic A' : 'Series A'), findsOneWidget);
        expect(find.text(l10n.commonRetry), findsNothing);
      },
    );
  }

  for (final target in LibraryDisplayTarget.values) {
    testWidgets(
      '$target search retry keeps the term and only shows zero on success',
      (tester) async {
        var attempts = 0;
        final pending = Completer<void>();
        Future<void> load() async {
          attempts++;
          if (attempts == 2) throw StateError('unavailable');
          if (attempts == 3) await pending.future;
        }

        final comics = target == LibraryDisplayTarget.comics;
        await _pumpLibraryPage(
          tester,
          target: target,
          width: comics ? 390 : 1200,
          beforeComics: comics ? load : null,
          beforeSeries: comics ? null : load,
          comics: [_comicViewObject('a', 'Comic A')],
          series: [_seriesViewObject('s', 'Series A')],
        );
        await tester.pumpAndSettle();
        final scope = ProviderScope.containerOf(
          tester.element(find.byType(LibraryPage)),
          listen: false,
        );
        scope
            .read(libraryQueryIntentProvider.notifier)
            .setDisplayTarget(target);
        await tester.enterText(find.byType(EditableText).first, '星河');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        await tester.pump();
        expect(find.text(l10n.librarySearchFailed), findsOneWidget);
        expect(find.text(l10n.filterResultCount(0)), findsNothing);
        expect(find.text(l10n.libraryNoMatchTitle), findsNothing);
        await tester.tap(find.text(l10n.commonRetry));
        await tester.tap(find.text(l10n.commonRetry));
        await tester.pump();
        expect(attempts, 3);
        expect(find.text('星河'), findsOneWidget);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text(l10n.libraryNoMatchTitle), findsOneWidget);
        expect(find.text(l10n.filterResultCount(0)), findsOneWidget);
        await tester.tap(find.text(l10n.libraryClearSearchTerm));
        await tester.pumpAndSettle();
        expect(find.text('星河'), findsNothing);
        expect(find.text(comics ? 'Comic A' : 'Series A'), findsOneWidget);
      },
    );
  }

  testWidgets('late random series require explicit refresh before display', (
    tester,
  ) async {
    var requests = 0;
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.series,
      comics: [],
      series: [_seriesViewObject('s', 'Series A')],
      randomSeriesRevision: () => ++requests,
    );
    await tester.pumpAndSettle();
    expect(find.text('Series A'), findsNothing);
    expect(find.text(l10n.libraryRandomSeriesExpired), findsOneWidget);
    expect(requests, 1);
    await tester.tap(find.text(l10n.libraryRefresh));
    await tester.pumpAndSettle();
    expect(find.text('Series A'), findsOneWidget);
    expect(find.text(l10n.libraryRandomSeriesExpired), findsNothing);
    expect(requests, 2);
  });

  testWidgets('refresh failure retains usable results until retry succeeds', (
    tester,
  ) async {
    var fails = false;
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: [_comicViewObject('a', 'Comic A')],
      beforeComics: () async {
        if (fails) throw StateError('offline');
      },
    );
    await tester.pumpAndSettle();
    fails = true;
    ProviderScope.containerOf(
      tester.element(find.byType(LibraryPage)),
      listen: false,
    ).invalidate(libraryComicsCatalogControllerProvider);
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.libraryShowingPrevious), findsOneWidget);
    expect(find.text('Comic A'), findsOneWidget);
    fails = false;
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text('Comic A'), findsOneWidget);
    expect(find.text(l10n.libraryShowingPrevious), findsNothing);
  });

  testWidgets('empty comics can start an incremental sync for this library', (
    tester,
  ) async {
    final commands = _ScanCommands();
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: [],
      management: commands,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.librarySyncThisLibrary));
    expect(commands.requests, [('lib-a', ScanMode.incremental)]);
  });

  testWidgets(
    'empty library explains a blocked sync without issuing a command',
    (tester) async {
      final commands = _ScanCommands();
      await _pumpLibraryPage(
        tester,
        target: LibraryDisplayTarget.comics,
        comics: [],
        management: commands,
        syncTarget: 'lib-b',
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.librarySyncThisLibrary), findsNothing);
      await tester.tap(find.text(l10n.librarySyncBlocked));
      expect(commands.requests, isEmpty);
    },
  );

  testWidgets('comic library menu hides collections and keeps scan actions', (
    tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      overrides: <Override>[
        browseLibraryIdProvider.overrideWithValue('lib-a'),
        librariesStateProvider.overrideWithValue(_currentLibrary),
      ],
      home: Consumer(
        builder: (context, ref, child) => Column(
          children: [
            for (final entry in buildLibraryOverflowEntries(
              context: context,
              ref: ref,
              sync: (
                running: false,
                status: LibrarySyncRowStatus.idle,
                all: false,
              ),
              showSelectionEntry: true,
            ).whereType<M3EMenuEntry>())
              Text(entry.label),
          ],
        ),
      ),
    );
    expect(find.text(l10n.comicCollectionOverflowEntry), findsNothing);
    expect(find.text(l10n.libraryScan), findsOneWidget);
    expect(find.text(l10n.catalogSelectionEnter), findsOneWidget);
  });

  testWidgets(
    'another library keeps refresh and selection, blocked scan explains on tap',
    (tester) async {
      await _pumpLibraryPage(
        tester,
        target: LibraryDisplayTarget.comics,
        comics: [_comicViewObject('a', 'Comic A')],
        syncTarget: 'lib-b',
      );
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      expect(find.text(l10n.libraryCancelScan), findsNothing);
      expect(find.text(l10n.libraryRefresh), findsOneWidget);
      expect(find.text(l10n.catalogSelectionEnter), findsOneWidget);
      await tester.tap(find.text(l10n.libraryScan));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('其他库正在同步，请稍后再试'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'browse routes both scan modes through the manual review command',
    (tester) async {
      final commands = _ScanCommands();
      await _pumpLibraryPage(
        tester,
        target: LibraryDisplayTarget.comics,
        comics: const [],
        management: commands,
      );
      for (final label in [l10n.libraryScan, l10n.libraryDeepScan]) {
        await tester.tap(find.byIcon(Icons.more_vert).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(commands.requests, [
        ('lib-a', ScanMode.incremental),
        ('lib-a', ScanMode.full),
      ]);
    },
  );

  testWidgets('the active library can cancel the sync run', (tester) async {
    var cancelled = false;
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: const [],
      syncTarget: 'lib-a',
      onCancel: () => cancelled = true,
    );
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    expect(find.text(l10n.libraryScan), findsNothing);
    await tester.tap(find.text(l10n.libraryCancelScan));
    await tester.pumpAndSettle();
    expect(cancelled, isTrue);
  });

  testWidgets('comics tab renders MD3E comic cards from the real catalog', (
    WidgetTester tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: <ComicBrowseViewObject>[
        _comicViewObject('c1', 'Comic One'),
        _comicViewObject('c2', 'Comic Two'),
      ],
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(ComicCard), findsNWidgets(2));
    expect(find.text('Comic One'), findsOneWidget);
  });

  testWidgets('series tab renders series names from the real catalog', (
    WidgetTester tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.series,
      comics: const <ComicBrowseViewObject>[],
      series: <SeriesBrowseViewObject>[_seriesViewObject('s1', 'Series Alpha')],
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(ComicCard), findsOneWidget);
    expect(find.text('Series Alpha'), findsOneWidget);
  });

  testWidgets('right-clicking a comic card opens the comic action menu', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await _pumpLibraryPage(
        tester,
        target: LibraryDisplayTarget.comics,
        comics: <ComicBrowseViewObject>[_comicViewObject('c1', 'Comic One')],
      );

      await tester.tap(find.byType(ComicCard), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text(l10n.comicDetailRead), findsOneWidget);
      expect(find.text(l10n.comicDetailEditMetadata), findsOneWidget);
      expect(find.text(l10n.comicDetailShowInExplorer), findsOneWidget);
      expect(find.text(l10n.comicDetailDelete), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('right-clicking a series card opens the series action menu', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await _pumpLibraryPage(
        tester,
        target: LibraryDisplayTarget.series,
        comics: const <ComicBrowseViewObject>[],
        series: <SeriesBrowseViewObject>[
          _seriesViewObject('s1', 'Series Alpha'),
        ],
      );

      await tester.tap(find.byType(ComicCard), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.text(l10n.comicDetailShowInExplorer), findsOneWidget);
      expect(find.text(l10n.comicDetailEditMetadata), findsOneWidget);
      expect(find.text(l10n.comicDetailRead), findsNothing);
      expect(find.text(l10n.comicDetailDelete), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('cancelling a pointer menu focuses the triggering series card', (
    tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.series,
      comics: const <ComicBrowseViewObject>[],
      series: <SeriesBrowseViewObject>[_seriesViewObject('s1', 'Series Alpha')],
    );
    await tester.pumpAndSettle();
    final search = find.byType(EditableText).first;
    final searchFocus = tester.widget<EditableText>(search).focusNode;
    searchFocus.requestFocus();
    await tester.pump();
    expect(searchFocus.hasFocus, isTrue);
    final card = find.byType(ComicCard);
    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text(l10n.comicDetailEditMetadata), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(searchFocus.hasFocus, isFalse);
    final focusedContext = FocusManager.instance.primaryFocus?.context;
    expect(focusedContext, isNotNull);
    expect(
      focusedContext!.findAncestorWidgetOfExactType<SeriesCardActions>(),
      isNotNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(find.text(l10n.comicDetailEditMetadata), findsOneWidget);
    expect(find.text(l10n.comicDetailShowInExplorer), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('series card exposes the same menu on hover and Shift+F10', (
    tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.series,
      comics: const <ComicBrowseViewObject>[],
      series: <SeriesBrowseViewObject>[_seriesViewObject('s1', 'Series Alpha')],
    );
    await tester.pumpAndSettle();
    final card = find.byType(ComicCard);
    final before = tester.getRect(card);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(card));
    await tester.pumpAndSettle();
    final more = find.descendant(
      of: find
          .ancestor(of: card, matching: find.byType(SeriesCardActions))
          .first,
      matching: find.byIcon(Icons.more_vert),
    );
    expect(more, findsOneWidget);
    expect(tester.getRect(card), before);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text(l10n.comicDetailShowInExplorer), findsOneWidget);
    expect(find.text(l10n.comicDetailEditMetadata), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    final FocusNode buttonFocus =
        tester
            .widget<M3EIconButton>(
              find.descendant(
                of: find
                    .ancestor(of: more, matching: find.byType(AppIconButton))
                    .first,
                matching: find.byType(M3EIconButton),
              ),
            )
            .focusNode ??
        Focus.of(tester.element(more));
    buttonFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text(l10n.comicDetailShowInExplorer), findsOneWidget);
    expect(find.text(l10n.comicDetailEditMetadata), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(buttonFocus.hasFocus, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('empty comics catalog shows the empty-library title', (
    WidgetTester tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: const <ComicBrowseViewObject>[],
    );

    expect(find.text(l10n.libraryEmptyTitle), findsOneWidget);
  });

  testWidgets('selection mode swaps the page header for the selection header', (
    WidgetTester tester,
  ) async {
    await _pumpLibraryPage(
      tester,
      target: LibraryDisplayTarget.comics,
      comics: <ComicBrowseViewObject>[
        _comicViewObject('c1', 'Comic One'),
        _comicViewObject('c2', 'Comic Two'),
      ],
      selection: const CatalogSelectionState(
        active: true,
        host: CatalogSelectionHost.libraryBrowse,
        selectedIds: <String>{'c1'},
      ),
    );

    expect(find.byType(LibrarySelectionHeader), findsOneWidget);
    expect(find.byTooltip(l10n.comicCollectionAddToCollection), findsNothing);
    expect(find.byType(LibraryPageHeader), findsNothing);
    expect(find.text(l10n.catalogSelectionSelectedCount(1)), findsOneWidget);
    expect(find.byType(ComicCard), findsNWidgets(2));
  });
}
