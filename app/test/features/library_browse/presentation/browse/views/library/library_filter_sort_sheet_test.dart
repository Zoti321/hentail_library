import 'package:flutter/material.dart';
import 'package:eromi/features/comic/public/comic_reading_status.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:eromi/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_filter_reset_actions.dart';
import 'package:eromi/features/series/public.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:eromi/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:eromi/features/comic/public.dart';
import 'package:eromi/features/comic_metadata/public.dart';
import 'package:eromi/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:eromi/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:eromi/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_filter_metadata_names_providers.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/views/library/library_filter_sort_sheet.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../../support/fakes/author_repository_test_fakes.dart';
import '../../../../../../support/pump_localized_app.dart';

class _FailingReset extends LibraryBrowsePreferencesRepositoryImpl {
  _FailingReset() : super(authors: const EmptyAuthorRepository());
  bool fail = true;

  @override
  Future<void> resetComicFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  }) async {
    if (fail) {
      // Simulate one successful removal before a later key fails.
      await saveComicMediaTypes(
        libraryId,
        const LibraryMediaTypeFilterSelection(),
      );
      throw StateError('offline');
    }
    await super.resetComicFilters(
      libraryId,
      keepGroupingAndSort: keepGroupingAndSort,
    );
  }

  @override
  Future<void> resetSeriesFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  }) async {
    if (fail) throw StateError('offline');
    await super.resetSeriesFilters(
      libraryId,
      keepGroupingAndSort: keepGroupingAndSort,
    );
  }
}

class _Facade extends LibraryPageFacadeNotifier {
  @override
  LibraryPageFacadeState build() => (
    displayTarget: ref.watch(libraryDisplayTargetProvider),
    keyword: 'keyword',
    isFilterSortCustomized: true,
    comicsPage: 1,
    seriesPage: 1,
    comicsPageSize: 40,
    seriesPageSize: 40,
  );
}

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Future<List<String>> Function()? parodies,
  Map<String, String>? authorLabels,
  _FailingReset? repository,
  LibraryDisplayTarget target = LibraryDisplayTarget.comics,
  Widget body = const LibraryFilterSortContent(),
}) async {
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer.test(
    retry: (count, error) => null,
    overrides: [
      if (repository == null)
        ...libraryBrowsePreferencesOverrides()
      else
        libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
          repository,
        ),
      authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
      libraryPageFacadeProvider.overrideWith(_Facade.new),
      libraryDisplayTargetProvider.overrideWithValue(target),
      if (authorLabels != null)
        libraryFilterAuthorLabelsProvider.overrideWithValue(authorLabels),
      libraryAuthorDictionaryStateProvider.overrideWithValue(
        const AsyncData([]),
      ),
      libraryTagDictionaryStateProvider.overrideWithValue(const AsyncData([])),
      libraryFilterParodyNamesProvider.overrideWith(
        (ref) async => parodies == null ? <String>[] : await parodies(),
      ),
      libraryFilterCharacterNamesProvider.overrideWith((ref) async => []),
    ],
  );
  container.read(browseLibraryIdProvider.notifier).setId('a');
  await container.read(libraryComicFiltersProvider('a').future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: buildLocalizedTestMaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: body)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('reading status choices filter only Comics and can be cleared', (
    tester,
  ) async {
    configureTestView(tester, const Size(1200, 1000));
    final container = await _pump(tester);
    await tester.ensureVisible(find.text('阅读状态'));
    await tester.tap(find.text('阅读状态'));
    await tester.pumpAndSettle();
    for (final (label, status) in [
      ('想读', ComicReadingStatus.wantToRead),
      ('在读', ComicReadingStatus.reading),
      ('读过', ComicReadingStatus.read),
      ('搁置', ComicReadingStatus.onHold),
      ('抛弃', ComicReadingStatus.dropped),
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(
        container.read(libraryComicFilterQueryProvider).readingStatus,
        status,
      );
    }
    await tester.tap(find.text('抛弃'));
    await tester.pumpAndSettle();
    expect(
      container.read(libraryComicFilterQueryProvider).readingStatus,
      isNull,
    );
  });

  testWidgets('Series filters do not offer Comic personal reading intent', (
    tester,
  ) async {
    configureTestView(tester, const Size(1200, 1000));
    await _pump(tester, target: LibraryDisplayTarget.series);
    expect(find.text('阅读状态'), findsNothing);
  });

  for (final target in LibraryDisplayTarget.values) {
    for (final width in [390.0, 1200.0]) {
      testWidgets('$target panel keeps group and sort expanded at $width', (
        tester,
      ) async {
        configureTestView(tester, Size(width, 1000));
        final container = await _pump(tester, target: target);
        expect(find.text('不分组'), findsOneWidget);
        final label = target == LibraryDisplayTarget.comics ? '阅读时间' : '漫画数量';
        final option = find.text(label);
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
        if (target == LibraryDisplayTarget.comics) {
          expect(
            container
                .read(activeLibraryComicFiltersProvider)
                .requireValue
                .sortOption
                .field,
            LibraryComicSortField.readAt,
          );
        } else {
          expect(
            container
                .read(activeLibrarySeriesFiltersProvider)
                .requireValue
                .sortOption
                .field,
            LibrarySeriesSortField.comicCount,
          );
        }
        expect(find.byType(ActionChip), findsNothing);
        expect(find.text('恢复默认筛选、分组和排序'), findsNothing);
        expect(find.byIcon(Symbols.settings_backup_restore), findsOneWidget);
      });
    }
    testWidgets(
      '$target reset icon keeps other libraries and retries failures',
      (tester) async {
        configureTestView(tester, const Size(1200, 1000));
        final repository = _FailingReset();
        final container = await _pump(
          tester,
          target: target,
          repository: repository,
        );
        await container.read(libraryComicFiltersProvider('b').future);
        await container
            .read(libraryComicFiltersProvider('b').notifier)
            .setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
        if (target == LibraryDisplayTarget.comics) {
          await container
              .read(activeLibraryComicFiltersNotifierProvider)
              .setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
        } else {
          await container.read(librarySeriesFiltersProvider('a').future);
          await container
              .read(activeLibrarySeriesFiltersNotifierProvider)
              .setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
        }
        await tester.pumpAndSettle();
        final reset = find.byIcon(Symbols.settings_backup_restore);
        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(find.text('筛选设置保存失败，请重试'), findsOneWidget);
        repository.fail = false;
        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(find.text('筛选设置保存失败，请重试'), findsNothing);
        if (target == LibraryDisplayTarget.comics) {
          expect(
            await container.refresh(libraryComicFiltersProvider('a').future),
            LibraryComicBrowsePreferences.defaults,
          );
        } else {
          expect(
            await container.refresh(librarySeriesFiltersProvider('a').future),
            LibrarySeriesBrowsePreferences.defaults,
          );
        }
        expect(
          (await container.refresh(libraryComicFiltersProvider('b').future))
              .ageRestriction,
          LibraryAgeRestrictionFilter.allAges,
        );
      },
    );
  }
  testWidgets(
    'retry restores dictionary without losing query or selected filters',
    (tester) async {
      configureTestView(tester, const Size(1080, 1080));
      int attempts = 0;
      final container = await _pump(
        tester,
        parodies: () async {
          if (++attempts == 1) throw StateError('unavailable');
          return ['Blue', 'Yellow'];
        },
      );
      await container
          .read(activeLibraryComicFiltersNotifierProvider)
          .toggleParody('Yellow');
      await tester.pumpAndSettle();
      await tester.tap(find.text('原作'));
      await tester.pumpAndSettle();
      expect(find.text('原作加载失败'), findsOneWidget);
      expect(find.text('无匹配项'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'Blu');
      await tester.tap(find.text('重新加载原作'));
      await tester.pumpAndSettle();
      expect(find.text('Blu'), findsOneWidget);
      expect(find.text('Blue'), findsOneWidget);
      expect(find.text('Yellow'), findsNothing);
      expect(
        container
            .read(activeLibraryComicFiltersProvider)
            .requireValue
            .parodyFilter
            .includeNames(),
        {'Yellow'},
      );
      await tester.enterText(find.byType(EditableText), 'Green');
      await tester.pumpAndSettle();
      expect(find.text('无匹配项'), findsOneWidget);
      await tester.tap(find.text('作者'));
      await tester.pumpAndSettle();
      expect(find.text('暂无作者'), findsOneWidget);
    },
  );

  testWidgets('clear filters keeps grouping and sort across reload', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      body: const LibraryFilterResetActions.suggestion(keyword: 'keyword'),
    );
    final filters = container.read(activeLibraryComicFiltersNotifierProvider);
    await filters.setGrouping(LibraryComicGrouping.none);
    await filters.setSortField(LibraryComicSortField.readAt);
    await filters.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
    await filters.setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除筛选，保留搜索词'));
    await tester.pumpAndSettle();
    final prefs = await container.refresh(
      libraryComicFiltersProvider('a').future,
    );
    expect(prefs.grouping, LibraryComicGrouping.none);
    expect(prefs.sortOption.field, LibraryComicSortField.readAt);
    expect(prefs.ageRestriction, LibraryAgeRestrictionFilter.unrestricted);
    expect(prefs.mediaTypeFilter.isActive, isFalse);
  });
  testWidgets('partial clear reconciles saved fields and keeps session picks', (
    tester,
  ) async {
    final repository = _FailingReset();
    final container = await _pump(
      tester,
      repository: repository,
      body: const LibraryFilterResetActions.suggestion(keyword: ''),
    );
    final filters = container.read(activeLibraryComicFiltersNotifierProvider);
    await filters.setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
    await filters.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
    await filters.toggleParody('Sky');
    await tester.pumpAndSettle();
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    final partial = container
        .read(activeLibraryComicFiltersProvider)
        .requireValue;
    expect(partial.mediaTypeFilter.isActive, isFalse);
    expect(partial.parodyFilter.includeNames(), {'Sky'});
    expect(partial.ageRestriction, LibraryAgeRestrictionFilter.allAges);
    expect(find.text('筛选设置保存失败，请重试'), findsOneWidget);
    repository.fail = false;
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('筛选设置保存失败，请重试'), findsNothing);
  });
}
