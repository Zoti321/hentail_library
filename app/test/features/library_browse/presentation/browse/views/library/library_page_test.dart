import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/l10n/app_localizations_zh.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/browse_view_object_mappers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_page.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_overflow_entries.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/shared/ui/catalog/selection/library_selection_header.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/patterns/library/library_page_header.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_cover_providers.dart';
import 'package:hentai_library/features/series/presentation/providers/series_cover_providers.dart';
import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/thumbnail/series_cover_source.dart';
import 'package:hentai_library/shared/ui/models/comic_cover_state.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:hentai_library/features/library_admin/public.dart';

import '../../../../../../support/pump_localized_app.dart';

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

const LibraryPagination _onePage = LibraryPagination(
  page: 1,
  totalPages: 1,
  totalCount: 2,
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
  _FixedComicsCatalog(this._state);

  final LibraryComicsCatalogState _state;

  @override
  Future<LibraryComicsCatalogState> build() async => _state;
}

class _FixedSeriesCatalog extends LibrarySeriesCatalogController {
  _FixedSeriesCatalog(this._state);

  final LibrarySeriesCatalogState _state;

  @override
  Future<LibrarySeriesCatalogState> build() async => _state;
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
}) async {
  configureTestView(tester, const Size(900, 800));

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
      libraryPageFacadeProvider.overrideWith(
        () => _FakeFacade(_facade(target)),
      ),
      libraryComicsCatalogControllerProvider.overrideWith(
        () => _FixedComicsCatalog(
          LibraryComicsCatalogState(
            items: comics,
            pagination: _onePage,
            filterQuery: '',
            hasReceivedFirstEmit: true,
            isComicTableEmpty: comics.isEmpty,
          ),
        ),
      ),
      librarySeriesCatalogControllerProvider.overrideWith(
        () => _FixedSeriesCatalog(
          LibrarySeriesCatalogState(
            items: series,
            pagination: _onePage,
            filterQuery: '',
            isSeriesTableEmpty: series.isEmpty,
          ),
        ),
      ),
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
  final AppLocalizationsZh l10n = AppLocalizationsZh();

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
        comics: const [],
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
