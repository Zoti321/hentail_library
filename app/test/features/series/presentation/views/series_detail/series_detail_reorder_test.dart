import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/features/series/domain/series_comic_page_item.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_folder_info.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_metadata.dart';
import 'package:hentai_library/features/series/presentation/providers/series_cover_providers.dart';
import 'package:hentai_library/features/series/presentation/providers/series_repository_providers.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_comics_catalog_controller.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_page_size_providers.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_reorder_mode_notifier.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_page.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/shared/domain/thumbnail/series_cover_source.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/presentation/providers/comic_return_series_providers.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_bus_providers.dart';
import 'package:hentai_library/shared/presentation/providers/library_reorder_providers.dart';
import 'package:hentai_library/shared/presentation/providers/reading_history_providers.dart';
import 'package:hentai_library/shared/presentation/providers/series_slot_providers.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';

import '../../../../../support/pump_app.dart';

class _Navigation extends Fake implements AppNavigator {
  final opened = <String>[];

  @override
  void pushComicDetail(String comicId) => opened.add(comicId);
}

class _Events extends Fake implements DomainEventBus {
  final published = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => published.add(event);
}

class _Catalog extends Fake implements SeriesRepository {
  Completer<void>? read;
  bool failRead = false;
  String? updatedTitle;
  List<String> ids = ['A', 'B', 'C', 'D', 'E'];
  final route = ValueNotifier('one');
  final progress = StreamController<Map<String, int>>.broadcast();
  int? totalCount;
  final navigation = _Navigation();
  final events = _Events();
  final writes = <List<String>>[];
  Completer<bool>? save;

  @override
  Future<List<String>> listOrderedComicIds(String seriesId) async =>
      ids.toList();

  @override
  Future<bool> setSeriesItemsOrderChecked({
    required String seriesId,
    required List<String> expectedComicIds,
    required List<String> orderedComicIds,
  }) async {
    expect(expectedComicIds, ids);
    writes.add(orderedComicIds);
    if (save != null && !(await save!.future)) return false;
    ids = orderedComicIds;
    return true;
  }

  @override
  Future<Series?> findById(String seriesId) async => Series(
    id: seriesId,
    folderInfo: SeriesFolderInfo(folderPath: '/lib/$seriesId'),
    metadata: SeriesMetadata(name: 'Series $seriesId'),
  );

  @override
  Future<PagedResult<SeriesComicPageItem>> fetchComicsPage({
    required String seriesId,
    required PageRequest request,
  }) async {
    if (read != null) await read!.future;
    if (failRead) throw StateError('read failed');
    final members = seriesId == 'one' ? ids : ['X', 'Y'];
    final page = members.skip(request.offset).take(request.pageSize);
    return PagedResult<SeriesComicPageItem>(
      items: [
        for (final id in page)
          (
            comic: Comic.restore(
              comicId: id,
              path: '/lib/$id.zip',
              resourceType: ResourceType.zip,
              resourceSize: 1,
              createdAt: DateTime.utc(2026),
              lastUpdatedAt: DateTime.utc(2026),
              title: id == 'B' && updatedTitle != null
                  ? updatedTitle!
                  : 'Volume $id',
              pageCount: id == 'B' && updatedTitle != null ? 20 : 10,
            ),
            sortOrder: ids.indexOf(id).toDouble(),
            sortOrderLocked: false,
          ),
      ],
      totalCount: totalCount ?? members.length,
      page: request.page,
      pageSize: request.pageSize,
    );
  }
}

Future<ProviderContainer> _open(WidgetTester tester, _Catalog catalog) async {
  await tester.binding.setSurfaceSize(const Size(1024, 1050));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(catalog.route.dispose);
  addTearDown(catalog.progress.close);
  await pumpApp(
    tester,
    home: Scaffold(
      body: ValueListenableBuilder(
        valueListenable: catalog.route,
        builder: (_, seriesId, _) => SeriesDetailPage(seriesId: seriesId),
      ),
    ),
    overrides: [
      seriesRepoProvider.overrideWithValue(catalog),
      exitLibraryReorderCommandProvider.overrideWithValue(() {}),
      libraryReorderActiveStateProvider.overrideWithValue(false),
      readingHistoryProgressProvider.overrideWith(
        (ref) => catalog.progress.stream,
      ),
      seriesCoverSourceProvider('two')
          .overrideWith((ref) async => const SeriesCoverMissing()),
      appNavigatorProvider.overrideWithValue(catalog.navigation),
      rememberComicReturnSeriesCommandProvider.overrideWithValue((id) {}),
      domainEventBusProvider.overrideWithValue(catalog.events),
      seriesDetailActivePageSizeProvider.overrideWith((ref) => 2),
      libraryRevisionStateProvider.overrideWithValue(
        const LibraryRevisionState(),
      ),
      seriesCoverSourceProvider('one')
          .overrideWith((ref) async => const SeriesCoverMissing()),
      seriesMemberCoverSlotProvider.overrideWithValue(
        (args) => Center(child: Text('Cover ${args.comicId}')),
      ),
      seriesMemberCardSlotProvider.overrideWithValue((args, child) => child),
      seriesMemberSelectionActionsSlotProvider.overrideWithValue(
        (context, ref, ids) async {},
      ),
    ],
  );
  if (catalog.read == null) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return ProviderScope.containerOf(
    tester.element(find.byType(SeriesDetailPage)),
  );
}

void _expectOrder(WidgetTester tester, String first, String second) {
  for (final prefix in ['Volume', 'Cover']) {
    expect(
      tester.getCenter(find.text('$prefix $first')).dx,
      lessThan(tester.getCenter(find.text('$prefix $second')).dx),
    );
  }
}

Future<void> _drag(WidgetTester tester, String id, String target) async {
  final start = tester.getCenter(find.text('Cover $id'));
  final end = tester.getCenter(find.text('Cover $target'));
  final gesture = await tester.startGesture(start);
  await tester.pump(const Duration(milliseconds: 600));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy((end - start) / 10);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pump();
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump();
}

AppLocalizations _strings(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(SeriesDetailPage)));

Future<void> _menu(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.more_vert));
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester) async {
  await _menu(tester);
  await tester.tap(find.text(_strings(tester).seriesReorderEnter));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a keyboard move uses the same checked command and announces the new position',
    (tester) async {
      final catalog = _Catalog();
      await _open(tester, catalog);
      await _enter(tester);
      final labels = _strings(tester);
      final card = tester.element(find.text('Cover A'));
      final focus = Focus.of(card).ancestors
          .firstWhere((node) => node.canRequestFocus);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(catalog.writes, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      _expectOrder(tester, 'B', 'A');
      expect(catalog.writes.single, ['B', 'A', 'C', 'D', 'E']);
      expect(find.text(labels.seriesReorderSaved(2)), findsOneWidget);
    },
  );
  for (final success in [false, true]) {
    testWidgets(
      'leaving during a save isolates its later result (success: $success)',
      (tester) async {
        final catalog = _Catalog()..save = Completer<bool>();
        await _open(tester, catalog);
        await _drag(tester, 'B', 'A');
        expect(catalog.writes, hasLength(1));
        catalog.route.value = 'two';
        await tester.pumpAndSettle();
        _expectOrder(tester, 'X', 'Y');
        if (success) {
          catalog.save!.complete(true);
        } else {
          catalog.save!.completeError(StateError('write failed'));
        }
        await tester.pumpAndSettle();
        expect(
          find.text(_strings(tester).seriesReorderPersistFailed),
          findsNothing,
        );
        expect(catalog.events.published, hasLength(success ? 1 : 0));
        _expectOrder(tester, 'X', 'Y');
        await tester.tap(find.text('Cover Y'));
        expect(catalog.navigation.opened, ['Y']);
      },
    );
  }
  testWidgets(
    'a pending membership change reconciles after conflict and clamps the current page',
    (tester) async {
      final catalog = _Catalog()..save = Completer<bool>();
      final scope = await _open(tester, catalog);
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();
      await _drag(tester, 'D', 'C');
      catalog.ids = ['A', 'B'];
      scope
          .read(seriesDetailComicsCatalogControllerProvider('one').notifier)
          .reloadKeepingPage();
      await tester.pump();
      await tester.pump();
      catalog.save!.complete(false);
      await tester.pumpAndSettle();
      _expectOrder(tester, 'A', 'B');
      expect(catalog.events.published, isEmpty);
      expect(find.text(_strings(tester).seriesReorderConflict), findsOneWidget);
      await tester.tap(find.text('Cover A'));
      expect(catalog.navigation.opened, ['A']);
    },
  );
  testWidgets('loading and a failed first read never imply an empty Series', (
    tester,
  ) async {
    final catalog = _Catalog()
      ..read = Completer<void>()
      ..failRead = true;
    await _open(tester, catalog);
    final labels = _strings(tester);
    expect(find.text(labels.seriesDetailNoComics), findsNothing);
    catalog.read!.complete();
    await tester.pumpAndSettle();
    expect(find.text(labels.seriesDetailNoComics), findsNothing);
    expect(find.text(labels.seriesReorderLoadFailed), findsOneWidget);
    catalog.failRead = false;
    catalog.ids = [];
    await tester.tap(find.text(labels.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(labels.seriesDetailNoComics), findsOneWidget);
    await _menu(tester);
    expect(find.text(labels.seriesReorderEnter), findsNothing);
  });
  testWidgets(
    'an inconsistent response cannot be reordered as a complete page',
    (tester) async {
      final catalog = _Catalog()..totalCount = 1;
      await _open(tester, catalog);
      await _menu(tester);
      expect(find.text(_strings(tester).seriesReorderEnter), findsNothing);
    },
  );
  for (final ids in [
    ['A'],
    ['A', 'A'],
  ]) {
    testWidgets('no reorder entry for insufficient unique identities ($ids)', (
      tester,
    ) async {
      final catalog = _Catalog()..ids = ids;
      await _open(tester, catalog);
      await _menu(tester);
      expect(find.text(_strings(tester).seriesReorderEnter), findsNothing);
    });
  }
  testWidgets(
    'metadata refresh updates the moved Comic without releasing the pending order',
    (tester) async {
      final catalog = _Catalog()..save = Completer<bool>();
      final scope = await _open(tester, catalog);
      await _drag(tester, 'B', 'A');
      catalog.updatedTitle = 'Updated B';
      catalog.progress.add({'B': 5});
      scope
          .read(seriesDetailComicsCatalogControllerProvider('one').notifier)
          .reloadKeepingPage();
      await tester.pump();
      await tester.pump();
      expect(
        tester.getCenter(find.text('Updated B')).dx,
        lessThan(tester.getCenter(find.text('Volume A')).dx),
      );
      expect(
        find.text(_strings(tester).comicDetailPageCount(20)),
        findsOneWidget,
      );
      final progress = find.byKey(kComicCardCoverProgressKey);
      expect(tester.widget<CoverReadProgressStrip>(progress).progress, 0.25);
      expect(
        tester.getCenter(progress).dx,
        tester.getCenter(find.text('Cover B')).dx,
      );
      catalog.save!.complete(true);
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'overflow starts reorder, Back exits first and selection is mutually exclusive',
    (tester) async {
      final catalog = _Catalog();
      final scope = await _open(tester, catalog);
      final labels = _strings(tester);
      await _enter(tester);
      expect(find.text(labels.seriesReorderActive), findsOneWidget);
      await tester.tapAt(tester.getCenter(find.text('Cover A')));
      expect(catalog.navigation.opened, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(labels.seriesReorderActive), findsNothing);
      await tester.tap(find.text('Cover A'));
      expect(catalog.navigation.opened, ['A']);
      await _enter(tester);
      scope
          .read(catalogSelectionProvider.notifier)
          .enter(CatalogSelectionHost.seriesDetail);
      await tester.pumpAndSettle();
      expect(scope.read(seriesReorderModeProvider).active, isFalse);
      await tester.tap(find.text('Cover A'));
      expect(scope.read(catalogSelectionProvider).selectedIds, {'A'});
      scope.read(seriesReorderModeProvider.notifier).enter('one');
      await tester.pumpAndSettle();
      expect(scope.read(catalogSelectionProvider).selectedIds, isEmpty);
      expect(find.text(labels.seriesReorderActive), findsOneWidget);
      catalog.route.value = 'two';
      await tester.pumpAndSettle();
      _expectOrder(tester, 'X', 'Y');
      expect(scope.read(seriesReorderModeProvider).active, isFalse);
    },
  );

  testWidgets(
    'failed write rolls back and allows a new drag without a false commit event',
    (tester) async {
      final catalog = _Catalog()..save = Completer<bool>();
      await _open(tester, catalog);
      await _drag(tester, 'B', 'A');
      _expectOrder(tester, 'B', 'A');
      catalog.save!.completeError(StateError('write failed'));
      await tester.pumpAndSettle();
      _expectOrder(tester, 'A', 'B');
      expect(
        find.text(_strings(tester).seriesReorderPersistFailed),
        findsOneWidget,
      );
      expect(catalog.events.published, isEmpty);
      catalog.save = null;
      await _drag(tester, 'B', 'A');
      await tester.pumpAndSettle();
      _expectOrder(tester, 'B', 'A');
      expect(catalog.writes, hasLength(2));
      expect(catalog.events.published, hasLength(1));
    },
  );

  testWidgets('reload error retains committed order and retry only reads', (
    tester,
  ) async {
    final catalog = _Catalog()..save = Completer<bool>();
    await _open(tester, catalog);
    await _drag(tester, 'B', 'A');
    catalog.failRead = true;
    catalog.save!.complete(true);
    await tester.pumpAndSettle();
    final labels = _strings(tester);
    _expectOrder(tester, 'B', 'A');
    expect(find.text(labels.seriesReorderRefreshFailed), findsOneWidget);
    expect(find.text(labels.seriesReorderPersistFailed), findsNothing);
    catalog.failRead = false;
    catalog.ids = ['B', 'C'];
    await tester.tap(find.text(labels.commonRetry));
    await tester.pumpAndSettle();
    _expectOrder(tester, 'B', 'C');
    expect(catalog.writes, hasLength(1));
    expect(catalog.events.published, hasLength(1));
  });

  testWidgets('no-op drop and stale page produce no write or notification', (
    tester,
  ) async {
    final catalog = _Catalog();
    final scope = await _open(tester, catalog);
    await _drag(tester, 'A', 'A');
    expect(scope.read(seriesReorderModeProvider).active, isFalse);
    expect(catalog.writes, isEmpty);
    catalog.ids = ['A', 'C'];
    await _drag(tester, 'B', 'A');
    await tester.pumpAndSettle();
    expect(find.text(_strings(tester).seriesReorderConflict), findsOneWidget);
    _expectOrder(tester, 'A', 'C');
    expect(catalog.writes, isEmpty);
    expect(catalog.events.published, isEmpty);
  });
  testWidgets(
    'Page 2 drag preserves earlier and later members and opens the moved Comic',
    (tester) async {
      final catalog = _Catalog();
      await _open(tester, catalog);
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();
      _expectOrder(tester, 'C', 'D');
      await _drag(tester, 'D', 'C');
      await tester.pumpAndSettle();
      expect(catalog.writes.single, ['A', 'B', 'D', 'C', 'E']);
      _expectOrder(tester, 'D', 'C');
      await tester.tap(find.text('Cover D'));
      expect(catalog.navigation.opened, ['D']);
    },
  );
  testWidgets(
    'drag holds the optimistic page through both stale and matching refreshes until save returns',
    (tester) async {
      final catalog = _Catalog()..save = Completer<bool>();
      final scope = await _open(tester, catalog);
      await _drag(tester, 'B', 'A');
      _expectOrder(tester, 'B', 'A');
      expect(catalog.writes.single, ['B', 'A', 'C', 'D', 'E']);
      expect(catalog.events.published, isEmpty);
      expect(find.text(_strings(tester).seriesReorderSaving), findsOneWidget);
      expect(
        find.byTooltip(_strings(tester).libraryPageSizeTooltip),
        findsNothing,
      );
      await tester.tap(find.text('2'), warnIfMissed: false);
      await tester.pump();
      expect(find.text(_strings(tester).seriesReorderSaving), findsOneWidget);
      for (final incoming in [
        ['A', 'B', 'C', 'D', 'E'],
        ['B', 'A', 'C', 'D', 'E'],
      ]) {
        catalog.ids = incoming;
        scope
            .read(seriesDetailComicsCatalogControllerProvider('one').notifier)
            .reloadKeepingPage();
        await tester.pump();
        await tester.pump();
        _expectOrder(tester, 'B', 'A');
      }
      await tester.tapAt(tester.getCenter(find.text('Cover B')));
      await _drag(tester, 'A', 'B');
      expect(catalog.navigation.opened, isEmpty);
      expect(catalog.writes, hasLength(1));
      catalog.save!.complete(true);
      await tester.pumpAndSettle();
      expect(catalog.events.published.single, isA<LibraryCatalogChanged>());
      await tester.tap(find.text('Cover B'));
      expect(catalog.navigation.opened, ['B']);
    },
  );
  testWidgets('adopts authoritative reordering with unchanged membership', (
    tester,
  ) async {
    final catalog = _Catalog();
    final scope = await _open(tester, catalog);
    _expectOrder(tester, 'A', 'B');
    catalog.ids = ['B', 'A', 'C', 'D', 'E'];
    scope
        .read(seriesDetailComicsCatalogControllerProvider('one').notifier)
        .reloadKeepingPage();
    await tester.pumpAndSettle();
    _expectOrder(tester, 'B', 'A');
    await tester.tap(find.text('Cover B'));
    expect(catalog.navigation.opened, ['B']);
  });
}
