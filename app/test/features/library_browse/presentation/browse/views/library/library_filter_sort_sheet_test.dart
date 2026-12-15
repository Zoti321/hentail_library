import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hentai_library/features/series/public.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/comic_metadata/public.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:hentai_library/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_filter_metadata_names_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_filter_sort_sheet.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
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
  testWidgets('missing author names do not prevent individual removal', (
    tester,
  ) async {
    final container = await _pump(
      tester,
      authorLabels: {'10': 'Alice', '20': 'Bob'},
    );
    final filters = container.read(activeLibraryComicFiltersNotifierProvider);
    for (final id in ['10', '20', '98765', '98766']) {
      await filters.toggleAuthor(id);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('9876'), findsNothing);
    await tester.tap(find.text('作者 · 包含 Alice'));
    await tester.pumpAndSettle();
    expect(find.text('作者 · 包含 2'), findsOneWidget);
    await tester.tap(find.text('作者 · 包含 2'));
    await tester.pumpAndSettle();
    expect(find.text('作者 · 包含 Bob'), findsOneWidget);
    expect(
      (await container.refresh(libraryComicFiltersProvider('a').future))
          .authorFilter
          .includeNames(),
      {'20'},
    );
  });

  testWidgets('partial clear reconciles saved fields and keeps session picks', (
    tester,
  ) async {
    final repository = _FailingReset();
    final container = await _pump(tester, repository: repository);
    final filters = container.read(activeLibraryComicFiltersNotifierProvider);
    await filters.setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
    await filters.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
    await filters.toggleParody('Sky');
    await tester.pumpAndSettle();
    expect(find.text('筛选 3 项'), findsOneWidget);
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('筛选 2 项'), findsOneWidget);
    expect(find.text('原作 · 包含 Sky'), findsOneWidget);
    expect(find.text('同时解除年龄限制'), findsOneWidget);
    expect(find.text('筛选设置保存失败，请重试'), findsOneWidget);
    repository.fail = false;
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('清除筛选'), findsNothing);
    expect(find.text('筛选设置保存失败，请重试'), findsNothing);
  });

  for (final action in ['清除筛选', '恢复默认筛选、分组和排序']) {
    for (final target in LibraryDisplayTarget.values) {
      testWidgets(
        'failed $target $action keeps age restriction and allows retry',
        (tester) async {
          final repository = _FailingReset();
          final container = await _pump(
            tester,
            target: target,
            repository: repository,
          );
          if (target == LibraryDisplayTarget.comics) {
            await container
                .read(activeLibraryComicFiltersNotifierProvider)
                .setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
          } else {
            await container
                .read(activeLibrarySeriesFiltersNotifierProvider)
                .setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
          }
          await tester.pumpAndSettle();
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          expect(find.text('筛选设置保存失败，请重试'), findsOneWidget);
          expect(find.text('同时解除年龄限制'), findsOneWidget);
          repository.fail = false;
          await tester.tap(find.text(action));
          await tester.pumpAndSettle();
          expect(find.text('筛选设置保存失败，请重试'), findsNothing);
          expect(find.text('同时解除年龄限制'), findsNothing);
        },
      );
    }
  }

  testWidgets(
    'series clear keeps sort and group, restore defaults affects only series',
    (tester) async {
      final container = await _pump(
        tester,
        target: LibraryDisplayTarget.series,
      );
      final comics = container.read(activeLibraryComicFiltersNotifierProvider);
      await comics.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
      final series = container.read(activeLibrarySeriesFiltersNotifierProvider);
      await series.setGrouping(LibrarySeriesGrouping.bySerializationStatus);
      await series.setSortField(LibrarySeriesSortField.comicCount);
      await series.setSerializationStatusFilter(
        LibrarySerializationStatusFilter.ongoing,
      );
      await tester.pumpAndSettle();
      expect(find.text('筛选 1 项'), findsOneWidget);
      await tester.tap(find.text('清除筛选'));
      await tester.pumpAndSettle();
      final prefs = await container.refresh(
        librarySeriesFiltersProvider('a').future,
      );
      expect(prefs.grouping, LibrarySeriesGrouping.bySerializationStatus);
      expect(prefs.sortOption.field, LibrarySeriesSortField.comicCount);
      expect(
        prefs.serializationStatusFilter,
        LibrarySerializationStatusFilter.unrestricted,
      );
      await tester.pumpAndSettle();
      expect(find.text('清除筛选'), findsNothing);
      await tester.tap(find.text('恢复默认筛选、分组和排序'));
      await tester.pumpAndSettle();
      expect(
        await container.refresh(librarySeriesFiltersProvider('a').future),
        LibrarySeriesBrowsePreferences.defaults,
      );
      expect(
        container
            .read(activeLibraryComicFiltersProvider)
            .requireValue
            .mediaTypeFilter
            .isActive,
        isTrue,
      );
    },
  );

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
      expect(find.text('原作 · 包含 Yellow'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'Green');
      await tester.pumpAndSettle();
      expect(find.text('无匹配项'), findsOneWidget);
      await tester.tap(find.text('作者'));
      await tester.pumpAndSettle();
      expect(find.text('暂无作者'), findsOneWidget);
    },
  );

  for (final width in [390.0, 1200.0]) {
    testWidgets('summary opens selected group at $width', (tester) async {
      configureTestView(tester, Size(width, 800));
      final container = await _pump(
        tester,
        body: const LibraryFilterSummary(target: LibraryDisplayTarget.comics),
      );
      expect(find.byType(ActionChip), findsNothing);
      final filters = container.read(activeLibraryComicFiltersNotifierProvider);
      await filters.setGrouping(LibraryComicGrouping.none);
      await tester.pumpAndSettle();
      expect(find.text('分组 · 不分组'), findsOneWidget);
      await filters.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
      await filters.toggleTag('Blue');
      await filters.toggleTag('Red');
      await tester.pumpAndSettle();
      expect(find.text('另有 1 项'), width == 390 ? findsOneWidget : findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final trigger = FocusManager.instance.primaryFocus;
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('暂无标签').hitTestable(), findsOneWidget);
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.text('筛选 2 项'), findsOneWidget);
      Navigator.of(tester.element(find.byType(LibraryFilterSortContent))).pop();
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(trigger));
    });
  }

  testWidgets(
    'collapsed filters show selection and remove one pick at a time',
    (tester) async {
      final container = await _pump(tester);
      final filters = container.read(activeLibraryComicFiltersNotifierProvider);
      await filters.toggleTag('Blue');
      await filters.toggleTag('Red');
      await filters.toggleTag('Red');
      await filters.toggleAuthor('98765432');
      await tester.pumpAndSettle();
      expect(find.text('筛选 2 项'), findsOneWidget);
      expect(find.text('包含 1 · 排除 1'), findsOneWidget);
      expect(find.textContaining('98765432'), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      expect(find.text('不分组'), findsNothing);
      await tester.tap(find.byTooltip('移除标签 · 包含 Blue'));
      await tester.pumpAndSettle();
      expect(
        container
            .read(activeLibraryComicFiltersProvider)
            .requireValue
            .tagFilter
            .excludeNames(),
        {'Red'},
      );
      expect(find.text('排除 1'), findsOneWidget);
    },
  );

  testWidgets('clear filters keeps grouping and sort across reload', (
    tester,
  ) async {
    final container = await _pump(tester);
    final filters = container.read(activeLibraryComicFiltersNotifierProvider);
    await filters.setGrouping(LibraryComicGrouping.none);
    await filters.setSortField(LibraryComicSortField.readAt);
    await filters.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
    await filters.setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
    await tester.pumpAndSettle();
    expect(find.text('同时解除年龄限制'), findsOneWidget);
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(find.text('同时解除年龄限制'), findsNothing);
    final prefs = await container.refresh(
      libraryComicFiltersProvider('a').future,
    );
    expect(prefs.grouping, LibraryComicGrouping.none);
    expect(prefs.sortOption.field, LibraryComicSortField.readAt);
    expect(prefs.ageRestriction, LibraryAgeRestrictionFilter.unrestricted);
    expect(prefs.mediaTypeFilter.isActive, isFalse);
  });
}
