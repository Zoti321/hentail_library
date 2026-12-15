import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/composition/composition_overrides.dart';
import 'package:hentai_library/composition/feature_state_overrides.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/series/domain/library_series_grouping.dart';
import 'package:hentai_library/features/series/domain/library_series_filter.dart';
import 'package:hentai_library/features/series/domain/library_series_sort_option.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:hentai_library/features/series/public/providers/series_repository_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/library_revision_notifier.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:test/test.dart';

import '../../../../../support/fakes/revision_throttle_test_fakes.dart';

class _ControllableLibraryRevision extends LibraryRevisionNotifier {
  @override
  LibraryRevisionState build() {
    return const LibraryRevisionState(revision: 1, hasReceivedFirstEmit: true);
  }

  void setStreamError(Object error) {
    state = state.copyWith(streamError: error);
  }

  void bumpRevision() {
    state = state.copyWith(revision: state.revision + 1, streamError: null);
  }
}

class _CountingSeriesRepo implements SeriesRepository {
  int fetchCount = 0;
  int countAllCallCount = 0;
  int tableTotalCount = 250;
  final List<String?> capturedBrowseQueries = <String?>[];

  @override
  Future<PagedResult<Series>> fetchPage({
    required PageRequest request,
    required LibrarySeriesFilter filter,
    required LibrarySeriesGrouping grouping,
    required LibrarySeriesSortOption sortOption,
  }) async {
    fetchCount++;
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
    fetchCount++;
    capturedBrowseQueries.add(filter.query);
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
  Future<int> countAll() async {
    countAllCallCount++;
    return tableTotalCount;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  _ControllableLibraryRevision revisionNotifier(ProviderContainer container) {
    return container.read(libraryRevisionProvider.notifier)
        as _ControllableLibraryRevision;
  }

  test(
    'streamError-only revision updates do not refetch series catalog',
    () async {
      final _CountingSeriesRepo repo = _CountingSeriesRepo();
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          ...featureStateOverrides(),
          ...bootstrapCompositionOverrides(),
          ...idleRevisionThrottleOverrides(),
          seriesRepoProvider.overrideWith((Ref ref) => repo),
          libraryRevisionProvider.overrideWith(
            _ControllableLibraryRevision.new,
          ),
          librarySeriesTabSortOptionProvider.overrideWith(
            (Ref ref) => const LibrarySeriesSortOption(
              field: LibrarySeriesSortField.random,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(librarySeriesCatalogControllerProvider.future);
      expect(repo.fetchCount, 1);

      revisionNotifier(container).setStreamError(StateError('stream failed'));
      await Future<void>.delayed(Duration.zero);
      expect(repo.fetchCount, 1);
    },
  );

  test('revision bump does not refetch random sort catalog', () async {
    final _CountingSeriesRepo repo = _CountingSeriesRepo();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        ...idleRevisionThrottleOverrides(),
        seriesRepoProvider.overrideWith((Ref ref) => repo),
        libraryRevisionProvider.overrideWith(_ControllableLibraryRevision.new),
        librarySeriesTabSortOptionProvider.overrideWith(
          (Ref ref) => const LibrarySeriesSortOption(
            field: LibrarySeriesSortField.random,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(repo.fetchCount, 1);

    revisionNotifier(container).bumpRevision();
    await Future<void>.delayed(Duration.zero);
    expect(repo.fetchCount, 1);
  });

  test('inactive series totals expire before the delayed refresh', () async {
    final repo = _CountingSeriesRepo();
    final container = ProviderContainer.test(
      overrides: [
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        ...idleRevisionThrottleOverrides(),
        seriesRepoProvider.overrideWithValue(repo),
        libraryRevisionProvider.overrideWith(_ControllableLibraryRevision.new),
        librarySeriesTabSortOptionProvider.overrideWithValue(
          const LibrarySeriesSortOption(field: LibrarySeriesSortField.name),
        ),
      ],
    );
    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(container.read(libraryDisplayedSeriesCountProvider), 0);
    revisionNotifier(container).bumpRevision();
    expect(container.read(libraryDisplayedSeriesCountProvider), isNull);
    expect(repo.fetchCount, 1);
    container
        .read(libraryQueryIntentProvider.notifier)
        .setDisplayTarget(LibraryDisplayTarget.series);
    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(container.read(libraryDisplayedSeriesCountProvider), 0);
  });

  test('revision bump still refetches deterministic sort catalog', () async {
    final _CountingSeriesRepo repo = _CountingSeriesRepo();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        ...idleRevisionThrottleOverrides(),
        seriesRepoProvider.overrideWith((Ref ref) => repo),
        libraryRevisionProvider.overrideWith(_ControllableLibraryRevision.new),
        librarySeriesTabSortOptionProvider.overrideWith(
          (Ref ref) =>
              const LibrarySeriesSortOption(field: LibrarySeriesSortField.name),
        ),
        libraryDisplayTargetProvider.overrideWithValue(
          LibraryDisplayTarget.series,
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(repo.fetchCount, 1);

    revisionNotifier(container).bumpRevision();
    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(repo.fetchCount, 2);
  });

  test(
    'commitKeyword refetches series browse with non-null filter.query',
    () async {
      final _CountingSeriesRepo repo = _CountingSeriesRepo();
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          ...featureStateOverrides(),
          ...bootstrapCompositionOverrides(),
          ...idleRevisionThrottleOverrides(),
          seriesRepoProvider.overrideWith((Ref ref) => repo),
          libraryRevisionProvider.overrideWith(
            _ControllableLibraryRevision.new,
          ),
          librarySeriesTabSortOptionProvider.overrideWith(
            (Ref ref) => const LibrarySeriesSortOption(
              field: LibrarySeriesSortField.name,
            ),
          ),
          libraryDisplayTargetProvider.overrideWithValue(
            LibraryDisplayTarget.series,
          ),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(libraryQueryIntentProvider.notifier)
          .setDisplayTarget(LibraryDisplayTarget.series);
      await container.read(librarySeriesCatalogControllerProvider.future);
      expect(repo.fetchCount, 1);
      expect(repo.capturedBrowseQueries.single, isNull);

      container.read(libraryQueryIntentProvider.notifier).commitKeyword('偶像大师');
      await container.read(librarySeriesCatalogControllerProvider.future);

      expect(repo.fetchCount, greaterThan(1));
      expect(repo.capturedBrowseQueries, contains('偶像大师'));
      expect(container.read(librarySeriesFiltersQueryProvider).query, '偶像大师');
    },
  );

  test('scoped browsing and search never depend on global counts', () async {
    final _CountingSeriesRepo repo = _CountingSeriesRepo();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        ...idleRevisionThrottleOverrides(),
        seriesRepoProvider.overrideWith((Ref ref) => repo),
        libraryRevisionProvider.overrideWith(_ControllableLibraryRevision.new),
        librarySeriesTabSortOptionProvider.overrideWith(
          (Ref ref) =>
              const LibrarySeriesSortOption(field: LibrarySeriesSortField.name),
        ),
        libraryDisplayTargetProvider.overrideWithValue(
          LibraryDisplayTarget.series,
        ),
      ],
    );
    addTearDown(container.dispose);

    container
        .read(libraryQueryIntentProvider.notifier)
        .setDisplayTarget(LibraryDisplayTarget.series);
    await container.read(librarySeriesCatalogControllerProvider.future);
    expect(repo.countAllCallCount, 0);

    container
        .read(libraryQueryIntentProvider.notifier)
        .commitKeyword('zzznomatch');
    await container.read(librarySeriesCatalogControllerProvider.future);

    expect(repo.countAllCallCount, 0);
  });
}
