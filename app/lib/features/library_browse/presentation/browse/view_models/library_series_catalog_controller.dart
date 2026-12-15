import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_notifier.dart';
import 'package:hentai_library/features/comic/public/contracts.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_jump.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_revision_coordinator.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_providers.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/catalog_pagination_engine.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/series/public.dart';

part 'library_series_catalog_controller.g.dart';

@Riverpod(keepAlive: true)
class LibrarySeriesCatalogController extends _$LibrarySeriesCatalogController {
  final CatalogPaginationEngine _pagination = CatalogPaginationEngine();

  // Imperative pagination cursor; rendered pagination remains in provider state.
  // ignore: riverpod_lint/avoid_public_notifier_properties
  int get pageIndex => _pagination.pageIndex;

  @override
  Future<LibrarySeriesCatalogState> build() async {
    // A cold Library must use its own preferences from the first request.
    final libraryId = ref.watch(browseLibraryIdProvider);
    final filters = librarySeriesFiltersProvider(libraryId);
    final sizes = libraryTabPageSizeProvider(libraryId);
    if (!ref.read(filters).hasValue || !ref.read(sizes).hasValue) {
      // The notifier survives rebuilds, but this particular Ref does not.
      final buildRef = ref;
      await (buildRef.watch(filters.future), buildRef.watch(sizes.future)).wait;
      if (!buildRef.mounted ||
          buildRef.read(browseLibraryIdProvider) != libraryId) {
        throw StateError('Catalog load superseded');
      }
    }
    _syncPaginationWithQueryKey();
    return _load();
  }

  void _syncPaginationWithQueryKey() {
    _pagination.syncQueryKey((
      ref.watch(librarySeriesFiltersQueryProvider),
      ref.watch(librarySeriesTabSortOptionProvider),
      ref.watch(librarySeriesTabGroupingProvider),
      ref.watch(librarySeriesTabPageSizeProvider),
    ));
  }

  Future<LibrarySeriesCatalogState> _load() async {
    final LibrarySeriesSortOption sortOption = ref.read(
      librarySeriesTabSortOptionProvider,
    );
    // 随机排序每次查询顺序不同；库 revision 被动刷新不应触发重排。
    if (sortOption.field != LibrarySeriesSortField.random) {
      // Watched revision stays subscribed for this catalog lifetime; no cached one-shot read.
      // ignore: riverpod_lint/only_use_keep_alive_inside_keep_alive
      ref.watch(
        libraryCatalogWatchRevisionProvider(LibraryDisplayTarget.series),
      );
    }
    final LibraryRevisionState revisionState = ref.read(
      libraryRevisionStateProvider,
    );

    final LibrarySeriesFilter filter = ref.read(
      librarySeriesFiltersQueryProvider,
    );
    var suggestions = const <BrowseSearchSuggestion>[];
    final PagedResult<SeriesBrowseViewObject> page = await _fetchPage(
      filter: filter,
      onSuggestions: (List<BrowseSearchSuggestion> next) {
        suggestions = next;
      },
    );
    final bool? previousIsTableEmpty = state.value?.isSeriesTableEmpty;
    final bool skipCountAll = shouldSkipTableCountAll(
      filterQuery: filter.query,
      filteredTotalCount: page.totalCount,
      previousIsTableEmpty: previousIsTableEmpty,
    );
    final int? tableTotalCount = skipCountAll
        ? null
        : await ref.read(seriesRepoProvider).countAll();

    return LibrarySeriesCatalogState(
      items: page.items,
      pagination: LibraryPagination(
        page: page.page,
        totalPages: page.totalPages,
        totalCount: page.totalCount,
        isLoading: false,
      ),
      filterQuery: filter.query ?? '',
      isSeriesTableEmpty: resolveIsTableEmpty(
        hasReceivedFirstEmit: revisionState.hasReceivedFirstEmit,
        skippedCountAll: skipCountAll,
        tableTotalCount: tableTotalCount,
        filteredTotalCount: page.totalCount,
        previousIsTableEmpty: previousIsTableEmpty,
      ),
      suggestions: suggestions,
    );
  }

  Future<PagedResult<SeriesBrowseViewObject>> _fetchPage({
    required LibrarySeriesFilter filter,
    required void Function(List<BrowseSearchSuggestion> suggestions)
    onSuggestions,
  }) {
    final LibrarySeriesSortOption sortOption = ref.read(
      librarySeriesTabSortOptionProvider,
    );
    final LibrarySeriesGrouping grouping = ref.read(
      librarySeriesTabGroupingProvider,
    );
    final int pageSize = ref.read(librarySeriesTabPageSizeProvider);
    return _pagination.fetchPage<SeriesBrowseViewObject>(
      pageSize: pageSize,
      fetch: (request) async {
        final (:page, :suggestions) = await ref
            .read(seriesRepoProvider)
            .fetchBrowsePage(
              request: request,
              filter: filter,
              grouping: grouping,
              sortOption: sortOption,
            );
        onSuggestions(<BrowseSearchSuggestion>[
          for (final s in suggestions)
            BrowseSearchSuggestion(
              kind: s.kind,
              label: s.label,
              replacementQuery: s.replacementQuery,
            ),
        ]);
        return page;
      },
    );
  }

  void setPage(int page) {
    if (_pagination.setPage(page)) {
      ref.invalidateSelf();
    }
  }

  /// 以当前已加载的总页数为界；目录尚未加载时忽略。
  void jump(PageJump jump) {
    final int? totalPages = state.value?.pagination.totalPages;
    if (totalPages != null && _pagination.jump(jump, totalPages)) {
      ref.invalidateSelf();
    }
  }

  void refresh() {
    _pagination.refresh();
    ref.invalidateSelf();
  }
}
