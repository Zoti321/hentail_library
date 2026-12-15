import 'dart:async';

import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic/public/contracts.dart';
import 'package:hentai_library/composition/composition_overrides.dart';
import 'package:hentai_library/composition/feature_state_overrides.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/series/domain/library_series_grouping.dart';
import 'package:hentai_library/features/series/domain/library_series_filter.dart';
import 'package:hentai_library/features/series/domain/library_series_sort_option.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_catalog_repository.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/series/public/providers/series_repository_providers.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/library_revision_notifier.dart';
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

class _FakeComicRepo implements ComicCatalogRepository {
  Completer<void>? delayedPage;
  int browseFetchCount = 0;
  final requests = <(String?, bool, int)>[];
  int countAllCallCount = 0;
  int tableTotalCount = 250;
  final List<String?> capturedBrowseQueries = <String?>[];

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
      totalCount: 0,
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
    requests.add((
      filter.libraryId,
      filter.needsMetadataOnly,
      request.pageSize,
    ));
    browseFetchCount++;
    if (request.page == 3 && delayedPage != null) await delayedPage!.future;
    capturedBrowseQueries.add(filter.query);
    return (
      page: PagedResult<ComicBrowseViewObject>(
        items: const <ComicBrowseViewObject>[],
        page: request.page,
        pageSize: request.pageSize,
        totalCount: 0,
      ),
      suggestions: const <BrowseSearchSuggestion>[],
    );
  }

  @override
  Future<int> countAll() async {
    countAllCallCount++;
    return tableTotalCount;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSeriesRepo implements SeriesRepository {
  final requests = <(String?, bool, int)>[];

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
      totalCount: 0,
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
    requests.add((filter.libraryId, filter.r18Only, request.pageSize));
    return (
      page: PagedResult<SeriesBrowseViewObject>(
        items: const <SeriesBrowseViewObject>[],
        page: request.page,
        pageSize: request.pageSize,
        totalCount: 0,
      ),
      suggestions:
          const <({String kind, String label, String? replacementQuery})>[],
    );
  }

  @override
  Future<int> countAll() async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  late _FakeComicRepo comicRepo;
  late _FakeSeriesRepo seriesRepo;

  ProviderContainer createContainer() {
    comicRepo = _FakeComicRepo();
    seriesRepo = _FakeSeriesRepo();
    final container = ProviderContainer(
      overrides: <Override>[
        ...libraryBrowsePreferencesOverrides(),
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        ...idleRevisionThrottleOverrides(),
        libraryRevisionProvider.overrideWith(_FakeLibraryRevision.new),
        authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
        comicCatalogRepositoryProvider.overrideWith((Ref ref) => comicRepo),
        seriesRepoProvider.overrideWith((Ref ref) => seriesRepo),
      ],
    );
    container.read(browseLibraryIdProvider.notifier).setId('a');
    return container;
  }

  test('the first query after switching uses the destination filters and page size', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    final repository = container.read(
      libraryBrowsePreferencesRepositoryProvider,
    );
    await repository.saveNeedsMetadataOnly('b', true);
    await repository.savePageSize('b', LibraryDisplayTarget.comics, 100);
    await container.read(libraryComicsCatalogControllerProvider.future);
    comicRepo.requests.clear();
    container.read(browseLibraryIdProvider.notifier).setId('b');
    await container.read(libraryComicsCatalogControllerProvider.future);
    expect(comicRepo.requests, isNotEmpty);
    expect(comicRepo.requests, everyElement(('b', true, 100)));
  });

  test(
    'the first Series query also uses the destination filters and page size',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final repository = container.read(
        libraryBrowsePreferencesRepositoryProvider,
      );
      await repository.saveSeriesAgeRestriction(
        'b',
        LibraryAgeRestrictionFilter.r18Only,
      );
      await repository.savePageSize('b', LibraryDisplayTarget.series, 200);
      await container.read(librarySeriesCatalogControllerProvider.future);
      seriesRepo.requests.clear();
      container.read(browseLibraryIdProvider.notifier).setId('b');
      await container.read(librarySeriesCatalogControllerProvider.future);
      expect(seriesRepo.requests, isNotEmpty);
      expect(seriesRepo.requests, everyElement(('b', true, 200)));
    },
  );

  test(
    'returning before preferences load does not fetch either tab twice',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      final scope = container.read(browseLibraryIdProvider.notifier);
      await container.read(libraryComicsCatalogControllerProvider.future);
      await container.read(librarySeriesCatalogControllerProvider.future);
      comicRepo.requests.clear();
      seriesRepo.requests.clear();
      scope.setId('b');
      expect(
        container.read(libraryComicsCatalogControllerProvider).isLoading,
        isTrue,
      );
      expect(
        container.read(librarySeriesCatalogControllerProvider).isLoading,
        isTrue,
      );
      scope.setId('a');
      await container.read(libraryComicsCatalogControllerProvider.future);
      await container.read(librarySeriesCatalogControllerProvider.future);
      await container.read(libraryComicFiltersProvider('b').future);
      await container.pump();
      expect(comicRepo.requests.map((r) => r.$1), ['a']);
      expect(seriesRepo.requests.map((r) => r.$1), ['a']);
    },
  );

  test(
    'previous counts survive refresh but never a new library or page',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);
      await container.read(libraryComicsCatalogControllerProvider.future);
      final controller = container.read(
        libraryComicsCatalogControllerProvider.notifier,
      );
      controller.setPage(2);
      expect(container.read(libraryDisplayedComicCountProvider), isNull);
      await container.read(libraryComicsCatalogControllerProvider.future);
      controller.refresh();
      expect(container.read(libraryDisplayedComicCountProvider), 0);
      final refreshed = await container.read(
        libraryComicsCatalogControllerProvider.future,
      );
      expect(refreshed.pagination.page, 2);
      container.read(browseLibraryIdProvider.notifier).setId('b');
      expect(container.read(libraryDisplayedComicCountProvider), isNull);
      await container.read(libraryComicsCatalogControllerProvider.future);
      expect(container.read(libraryDisplayedComicCountProvider), 0);
    },
  );

  test('a superseded response cannot rewind the next page request', () async {
    final container = createContainer();
    addTearDown(container.dispose);
    await container.read(libraryComicsCatalogControllerProvider.future);
    final controller = container.read(
      libraryComicsCatalogControllerProvider.notifier,
    );
    comicRepo.delayedPage = Completer<void>();
    controller.setPage(3);
    expect(container.read(libraryDisplayedComicCountProvider), isNull);
    controller.setPage(4);
    await container.read(libraryComicsCatalogControllerProvider.future);
    comicRepo.delayedPage!.complete();
    await container.pump();
    controller.refresh();
    final result = await container.read(
      libraryComicsCatalogControllerProvider.future,
    );
    expect(result.pagination.page, 4);
  });

  test('page index resets when comics sort changes', () async {
    final ProviderContainer container = createContainer();
    addTearDown(container.dispose);

    await container.read(libraryComicFiltersProvider('a').future);
    await container.read(libraryComicsCatalogControllerProvider.future);
    final LibraryComicsCatalogController controller = container.read(
      libraryComicsCatalogControllerProvider.notifier,
    );
    controller.setPage(4);
    expect(controller.pageIndex, 4);
    await container.read(libraryComicsCatalogControllerProvider.future);

    await container
        .read(activeLibraryComicFiltersNotifierProvider)
        .setSortField(LibraryComicSortField.createdAt);
    await container.read(libraryComicsCatalogControllerProvider.future);
    expect(
      container.read(libraryComicsCatalogControllerProvider.notifier).pageIndex,
      1,
    );
  });

  test('display target change does not reset comics page index', () async {
    final ProviderContainer container = createContainer();
    addTearDown(container.dispose);

    await container.read(libraryComicFiltersProvider('a').future);
    await container.read(libraryComicsCatalogControllerProvider.future);
    container.read(libraryComicsCatalogControllerProvider.notifier).setPage(4);
    await container.read(libraryComicsCatalogControllerProvider.future);
    container
        .read(libraryQueryIntentProvider.notifier)
        .setDisplayTarget(LibraryDisplayTarget.series);
    await container.read(libraryComicsCatalogControllerProvider.future);
    expect(
      container.read(libraryComicsCatalogControllerProvider.notifier).pageIndex,
      4,
    );
  });

  test(
    'query key change does not mutate page index during provider read',
    () async {
      final ProviderContainer container = createContainer();
      addTearDown(container.dispose);

      await container.read(libraryComicFiltersProvider('a').future);
      await container.read(libraryComicsCatalogControllerProvider.future);
      container
          .read(libraryComicsCatalogControllerProvider.notifier)
          .setPage(2);
      await container.read(libraryComicsCatalogControllerProvider.future);

      await container
          .read(activeLibraryComicFiltersNotifierProvider)
          .setSortField(LibraryComicSortField.createdAt);
      // 变更 query key 后读取目录不应在 provider rebuild 期间抛错。
      await expectLater(
        container.read(libraryComicsCatalogControllerProvider.future),
        completes,
      );
      expect(
        container
            .read(libraryComicsCatalogControllerProvider.notifier)
            .pageIndex,
        1,
      );
    },
  );

  test(
    'commitKeyword refetches comics browse with non-null filter.query',
    () async {
      final ProviderContainer container = createContainer();
      addTearDown(container.dispose);

      await container.read(libraryComicFiltersProvider('a').future);
      await container.read(libraryComicsCatalogControllerProvider.future);
      expect(comicRepo.browseFetchCount, 1);
      expect(comicRepo.capturedBrowseQueries.single, isNull);

      container.read(libraryQueryIntentProvider.notifier).commitKeyword('偶像大师');
      await container.read(libraryComicsCatalogControllerProvider.future);

      expect(comicRepo.browseFetchCount, greaterThan(1));
      expect(comicRepo.capturedBrowseQueries, contains('偶像大师'));
      expect(container.read(libraryComicFilterQueryProvider).query, '偶像大师');
    },
  );

  test('scoped browsing and search never depend on global counts', () async {
    final ProviderContainer container = createContainer();
    addTearDown(container.dispose);

    await container.read(libraryComicFiltersProvider('a').future);
    await container.read(libraryComicsCatalogControllerProvider.future);
    expect(comicRepo.countAllCallCount, 0);

    container
        .read(libraryQueryIntentProvider.notifier)
        .commitKeyword('zzznomatch');
    await container.read(libraryComicsCatalogControllerProvider.future);

    expect(comicRepo.countAllCallCount, 0);
  });
}
