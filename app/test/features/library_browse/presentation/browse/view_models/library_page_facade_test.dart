import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:flutter/widgets.dart';
import 'package:hentai_library/features/comic/domain/value_objects/browse_search_suggestion.dart';
import 'package:hentai_library/features/comic/domain/value_objects/library_comic_grouping.dart';
import 'package:hentai_library/composition/composition_overrides.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/feature_state_overrides.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/comic/domain/value_objects/library_comic_filter.dart';
import 'package:hentai_library/features/comic/domain/value_objects/library_comic_sort_option.dart';
import 'package:hentai_library/features/series/domain/library_series_grouping.dart';
import 'package:hentai_library/features/series/domain/library_series_filter.dart';
import 'package:hentai_library/features/series/domain/library_series_sort_option.dart';
import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_jump.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_catalog_repository.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_notifier.dart';
import 'package:hentai_library/features/series/public/providers/series_repository_providers.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/library_revision_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../support/fakes/author_repository_test_fakes.dart';
import '../../../../../support/fakes/revision_throttle_test_fakes.dart';

class _FakeLibraryRevision extends LibraryRevisionNotifier {
  @override
  LibraryRevisionState build() {
    return const LibraryRevisionState(revision: 1, hasReceivedFirstEmit: true);
  }
}

/// 固定 250 条记录：默认 page size 50 下共 5 页。
class _FakeComicRepo implements ComicCatalogRepository {
  @override
  Future<PagedResult<Comic>> fetchComicsPage({
    required PageRequest request,
    required LibraryComicFilter filter,
    required LibraryComicGrouping grouping,
    required LibraryComicSortOption sortOption,
  }) async {
    return PagedResult<Comic>(
      items: const <Comic>[],
      page: request.page,
      pageSize: request.pageSize,
      totalCount: 250,
    );
  }

  @override
  Future<
    ({
      PagedResult<ComicBrowseViewObject> page,
      List<BrowseSearchSuggestion> suggestions,
    })
  >
  fetchComicsBrowsePage({
    required PageRequest request,
    required LibraryComicFilter filter,
    required LibraryComicGrouping grouping,
    required LibraryComicSortOption sortOption,
  }) async {
    return (
      page: PagedResult<ComicBrowseViewObject>(
        items: const <ComicBrowseViewObject>[],
        page: request.page,
        pageSize: request.pageSize,
        totalCount: 250,
      ),
      suggestions: const <BrowseSearchSuggestion>[],
    );
  }

  @override
  Future<int> countAll() async => 250;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSeriesRepo implements SeriesRepository {
  @override
  Future<PagedResult<Series>> fetchPage({
    required PageRequest request,
    required LibrarySeriesFilter filter,
    required LibrarySeriesGrouping grouping,
    required LibrarySeriesSortOption sortOption,
  }) async {
    return PagedResult<Series>(
      items: const <Series>[],
      page: request.page,
      pageSize: request.pageSize,
      totalCount: 250,
    );
  }

  @override
  Future<
    ({
      PagedResult<SeriesBrowseViewObject> page,
      List<({String kind, String label, String? replacementQuery})> suggestions,
    })
  >
  fetchBrowsePage({
    required PageRequest request,
    required LibrarySeriesFilter filter,
    required LibrarySeriesGrouping grouping,
    required LibrarySeriesSortOption sortOption,
  }) async {
    return (
      page: PagedResult<SeriesBrowseViewObject>(
        items: const <SeriesBrowseViewObject>[],
        page: request.page,
        pageSize: request.pageSize,
        totalCount: 250,
      ),
      suggestions:
          const <({String kind, String label, String? replacementQuery})>[],
    );
  }

  @override
  Future<int> countAll() async => 250;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// 模拟被 override 的漫画目录（如搜索页换用另一数据源）。
class _OverriddenComicsCatalog extends LibraryComicsCatalogController {
  final List<PageJump> jumps = <PageJump>[];

  @override
  Future<LibraryComicsCatalogState> build() async {
    return const LibraryComicsCatalogState(
      items: <ComicBrowseViewObject>[],
      pagination: LibraryPagination(
        page: 3,
        totalPages: 7,
        totalCount: 140,
        isLoading: false,
      ),
      filterQuery: '',
      hasReceivedFirstEmit: true,
      isComicTableEmpty: false,
    );
  }

  @override
  void jump(PageJump jump) => jumps.add(jump);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  ProviderContainer createContainer({
    List<Override> extraOverrides = const <Override>[],
  }) {
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...libraryBrowsePreferencesOverrides(),
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        ...extraOverrides,
        ...idleRevisionThrottleOverrides(),
        libraryRevisionProvider.overrideWith(_FakeLibraryRevision.new),
        comicCatalogRepositoryProvider.overrideWith(
          (Ref ref) => _FakeComicRepo(),
        ),
        seriesRepoProvider.overrideWith((Ref ref) => _FakeSeriesRepo()),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(libraryPageFacadeProvider, (_, _) {});
    return container;
  }

  /// Mounting the container moves Riverpod's refresh scheduling onto frames,
  /// so fake-clock tests leave no pending zero-duration timers behind.
  Future<ProviderContainer> pumpContainer(WidgetTester tester) async {
    final ProviderContainer container = createContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SizedBox.shrink(),
      ),
    );
    return container;
  }

  test('selectDisplayTarget switches the visible tab', () {
    final ProviderContainer container = createContainer();
    expect(
      container.read(libraryPageFacadeProvider).displayTarget,
      LibraryDisplayTarget.comics,
    );

    container
        .read(libraryPageFacadeProvider.notifier)
        .selectDisplayTarget(LibraryDisplayTarget.series);

    expect(
      container.read(libraryPageFacadeProvider).displayTarget,
      LibraryDisplayTarget.series,
    );
  });

  testWidgets('setKeyword applies after the debounce window', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await pumpContainer(tester);
    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );

    facade.setKeyword('first');
    facade.setKeyword('  second ');
    await tester.pump(const Duration(milliseconds: 100));
    expect(container.read(libraryPageFacadeProvider).keyword, '');

    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(libraryPageFacadeProvider).keyword, 'second');
  });

  test('comic and series keywords stay independent across tabs', () {
    final ProviderContainer container = createContainer();
    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );

    facade.commitKeyword('comic-kw');
    expect(container.read(libraryPageFacadeProvider).keyword, 'comic-kw');
    expect(
      container.read(libraryQueryIntentProvider).comicKeyword,
      'comic-kw',
    );
    expect(container.read(libraryQueryIntentProvider).seriesKeyword, isEmpty);

    facade.selectDisplayTarget(LibraryDisplayTarget.series);
    expect(container.read(libraryPageFacadeProvider).keyword, isEmpty);

    facade.commitKeyword('series-kw');
    expect(container.read(libraryPageFacadeProvider).keyword, 'series-kw');
    expect(
      container.read(libraryQueryIntentProvider).comicKeyword,
      'comic-kw',
    );
    expect(
      container.read(libraryQueryIntentProvider).seriesKeyword,
      'series-kw',
    );

    facade.selectDisplayTarget(LibraryDisplayTarget.comics);
    expect(container.read(libraryPageFacadeProvider).keyword, 'comic-kw');

    facade.clearActiveKeyword();
    expect(container.read(libraryPageFacadeProvider).keyword, isEmpty);
    expect(container.read(libraryQueryIntentProvider).comicKeyword, isEmpty);
    expect(
      container.read(libraryQueryIntentProvider).seriesKeyword,
      'series-kw',
    );
  });

  test('commitKeyword trims and applies immediately', () {
    final ProviderContainer container = createContainer();
    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );

    facade.commitKeyword('  alpha  ');
    expect(container.read(libraryPageFacadeProvider).keyword, 'alpha');

    facade.commitKeyword('   ');
    expect(container.read(libraryPageFacadeProvider).keyword, isEmpty);

    facade.commitKeyword('beta');
    facade.clearActiveKeyword();
    expect(container.read(libraryPageFacadeProvider).keyword, isEmpty);
  });

  testWidgets(
    'resetFilters restores the active tab filters and can clear keyword',
    (WidgetTester tester) async {
      final ProviderContainer container = await pumpContainer(tester);
      final LibraryPageFacadeNotifier facade = container.read(
        libraryPageFacadeProvider.notifier,
      );
      await container.read(libraryComicFiltersProvider.future);
      await container
          .read(libraryComicFiltersProvider.notifier)
          .setAgeRestriction(LibraryAgeRestrictionFilter.r18Only);
      facade.setKeyword('kw');
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        container.read(libraryPageFacadeProvider).isFilterSortCustomized,
        true,
      );

      await facade.resetFilters();
      expect(
        container.read(libraryPageFacadeProvider).isFilterSortCustomized,
        false,
      );
      expect(container.read(libraryPageFacadeProvider).keyword, 'kw');

      await facade.resetFilters(clearKeyword: true);
      expect(container.read(libraryPageFacadeProvider).keyword, '');
    },
  );

  test('resetFilters only touches the active tab', () async {
    final ProviderContainer container = createContainer();
    await container.read(libraryComicFiltersProvider.future);
    await container
        .read(libraryComicFiltersProvider.notifier)
        .setAgeRestriction(LibraryAgeRestrictionFilter.r18Only);
    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );

    facade.selectDisplayTarget(LibraryDisplayTarget.series);
    await facade.resetFilters();

    expect(
      (await container.read(libraryComicFiltersProvider.future)).ageRestriction,
      LibraryAgeRestrictionFilter.r18Only,
    );
  });

  test('jumpPage moves the requested tab within its page range', () async {
    final ProviderContainer container = createContainer();
    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );
    Future<int?> comicsPageAfter(PageJump jump) async {
      facade.jumpPage(LibraryDisplayTarget.comics, jump);
      await container.read(libraryComicsCatalogControllerProvider.future);
      return container.read(libraryPageFacadeProvider).comicsPage;
    }

    await container.read(libraryComicsCatalogControllerProvider.future);
    expect(container.read(libraryPageFacadeProvider).comicsPage, 1);

    expect(await comicsPageAfter(PageJump.next), 2);
    expect(await comicsPageAfter(PageJump.last), 5);
    expect(await comicsPageAfter(PageJump.next), 5);
    expect(await comicsPageAfter(PageJump.previous), 4);
    expect(await comicsPageAfter(PageJump.first), 1);
  });

  test('jumpPage on series leaves the comics page alone', () async {
    final ProviderContainer container = createContainer();
    await container.read(libraryComicsCatalogControllerProvider.future);
    await container.read(librarySeriesCatalogControllerProvider.future);

    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );
    // Facade 只 watch 活跃 Tab 页码；先切到系列再翻页，再切回漫画确认未变。
    facade.selectDisplayTarget(LibraryDisplayTarget.series);
    await container.read(librarySeriesCatalogControllerProvider.future);
    facade.jumpPage(LibraryDisplayTarget.series, PageJump.next);
    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(container.read(libraryPageFacadeProvider).seriesPage, 2);

    facade.selectDisplayTarget(LibraryDisplayTarget.comics);
    await container.read(libraryComicsCatalogControllerProvider.future);
    expect(container.read(libraryPageFacadeProvider).comicsPage, 1);
  });

  test('setPageSize applies to the active tab only', () async {
    final ProviderContainer container = createContainer();
    await container.read(libraryTabPageSizeProvider.future);
    final LibraryPageFacadeNotifier facade = container.read(
      libraryPageFacadeProvider.notifier,
    );

    facade.selectDisplayTarget(LibraryDisplayTarget.series);
    await facade.setPageSize(100);

    final LibraryPageFacadeState state = container.read(
      libraryPageFacadeProvider,
    );
    expect(state.seriesPageSize, 100);
    expect(state.comicsPageSize, 50);
  });

  group('libraryPageShouldScrollToTop', () {
    const LibraryPageFacadeState base = (
      displayTarget: LibraryDisplayTarget.comics,
      keyword: '',
      isFilterSortCustomized: false,
      comicsPage: 1,
      seriesPage: 1,
      comicsPageSize: 50,
      seriesPageSize: 50,
    );
    LibraryPageFacadeState copy({
      LibraryDisplayTarget displayTarget = LibraryDisplayTarget.comics,
      String keyword = '',
      bool isFilterSortCustomized = false,
      int? comicsPage = 1,
      int? seriesPage = 1,
      int comicsPageSize = 50,
      int seriesPageSize = 50,
    }) {
      return (
        displayTarget: displayTarget,
        keyword: keyword,
        isFilterSortCustomized: isFilterSortCustomized,
        comicsPage: comicsPage,
        seriesPage: seriesPage,
        comicsPageSize: comicsPageSize,
        seriesPageSize: seriesPageSize,
      );
    }

    test('first emission does not scroll', () {
      expect(libraryPageShouldScrollToTop(null, base), false);
    });

    test('tab switch scrolls', () {
      expect(
        libraryPageShouldScrollToTop(
          base,
          copy(displayTarget: LibraryDisplayTarget.series),
        ),
        true,
      );
    });

    test('page turn on either tab scrolls', () {
      expect(libraryPageShouldScrollToTop(base, copy(comicsPage: 2)), true);
      expect(libraryPageShouldScrollToTop(base, copy(seriesPage: 3)), true);
    });

    test('catalog first load or reload gap does not scroll', () {
      expect(libraryPageShouldScrollToTop(copy(comicsPage: null), base), false);
      expect(libraryPageShouldScrollToTop(base, copy(seriesPage: null)), false);
    });

    test('page size change scrolls', () {
      expect(
        libraryPageShouldScrollToTop(base, copy(seriesPageSize: 100)),
        true,
      );
    });

    test('keyword change scrolls', () {
      expect(libraryPageShouldScrollToTop(base, copy(keyword: 'x')), true);
    });

    test('filter customization alone does not scroll', () {
      expect(
        libraryPageShouldScrollToTop(
          base,
          copy(isFilterSortCustomized: true),
        ),
        false,
      );
    });
  });

  test(
    'reads and commands an overridden catalog through the same seam',
    () async {
      final _OverriddenComicsCatalog catalog = _OverriddenComicsCatalog();
      final ProviderContainer container = createContainer(
        extraOverrides: <Override>[
          libraryComicsCatalogControllerProvider.overrideWith(() => catalog),
        ],
      );
      await container.read(libraryComicsCatalogControllerProvider.future);

      expect(container.read(libraryPageFacadeProvider).comicsPage, 3);

      container
          .read(libraryPageFacadeProvider.notifier)
          .jumpPage(LibraryDisplayTarget.comics, PageJump.next);

      expect(catalog.jumps, <PageJump>[PageJump.next]);
    },
  );
}
