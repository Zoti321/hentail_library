import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_notifier.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_revision_coordinator.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_providers.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_jump.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/catalog_pagination_engine.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'library_comics_catalog_controller.g.dart';

@Riverpod(keepAlive: true)
class LibraryComicsCatalogController extends _$LibraryComicsCatalogController {
  final CatalogPaginationEngine _pagination = CatalogPaginationEngine();

  // Imperative pagination cursor; rendered pagination remains in provider state.
  // ignore: riverpod_lint/avoid_public_notifier_properties
  int get pageIndex => _pagination.pageIndex;

  @override
  Future<LibraryComicsCatalogState> build() async {
    // A cold Library must use its own preferences from the first request.
    final libraryId = ref.watch(browseLibraryIdProvider);
    final filters = libraryComicFiltersProvider(libraryId);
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

  /// 分页查询键 =（装配后的 list filter，分组/排序，每页数量）；任一变化即回到第 1 页。
  /// list filter 已含 keyword / facets / libraryId（与 series 侧整份 filter 入 key 对齐）。
  void _syncPaginationWithQueryKey() {
    final LibraryComicFilter filter = ref.watch(
      libraryComicFilterQueryProvider,
    );
    final LibraryComicBrowsePreferences prefs = ref
        .watch(activeLibraryComicFiltersProvider)
        .requireValue;
    final int pageSize = ref.watch(libraryComicsTabPageSizeProvider);
    _pagination.syncQueryKey((
      filter,
      prefs.grouping,
      prefs.sortOption,
      pageSize,
    ));
  }

  Future<LibraryComicsCatalogState> _load() async {
    // Comics sort has no `random` field (unlike Series); always watch revision.
    // If random comics sort is added later, exempt revision like Series (P2-8).
    // Watched revision stays subscribed for this catalog lifetime; no cached one-shot read.
    // ignore: riverpod_lint/only_use_keep_alive_inside_keep_alive
    ref.watch(libraryCatalogWatchRevisionProvider(LibraryDisplayTarget.comics));

    final LibraryRevisionState revisionState = ref.read(
      libraryRevisionStateProvider,
    );
    if (revisionState.streamError != null) {
      throw revisionState.streamError!;
    }

    final LibraryComicFilter filter = ref.read(libraryComicFilterQueryProvider);
    var suggestions = const <BrowseSearchSuggestion>[];
    final PagedResult<ComicBrowseViewObject> page = await _fetchPage(
      filter: filter,
      onSuggestions: (List<BrowseSearchSuggestion> next) {
        suggestions = next;
      },
    );
    final bool? previousIsTableEmpty = state.value?.isComicTableEmpty;
    final bool skipCountAll = shouldSkipTableCountAll(
      filterQuery: filter.query,
      filteredTotalCount: page.totalCount,
      previousIsTableEmpty: previousIsTableEmpty,
    );
    final int? tableTotalCount = skipCountAll
        ? null
        : await ref.read(comicCatalogRepositoryProvider).countAll();

    return LibraryComicsCatalogState(
      items: page.items,
      pagination: LibraryPagination(
        page: page.page,
        totalPages: page.totalPages,
        totalCount: page.totalCount,
        isLoading: false,
      ),
      filterQuery: filter.query ?? '',
      hasReceivedFirstEmit: revisionState.hasReceivedFirstEmit,
      isComicTableEmpty: resolveIsTableEmpty(
        hasReceivedFirstEmit: revisionState.hasReceivedFirstEmit,
        skippedCountAll: skipCountAll,
        tableTotalCount: tableTotalCount,
        filteredTotalCount: page.totalCount,
        previousIsTableEmpty: previousIsTableEmpty,
      ),
      suggestions: suggestions,
    );
  }

  Future<PagedResult<ComicBrowseViewObject>> _fetchPage({
    required LibraryComicFilter filter,
    required void Function(List<BrowseSearchSuggestion> suggestions)
    onSuggestions,
  }) {
    final LibraryComicBrowsePreferences filters = ref
        .read(activeLibraryComicFiltersProvider)
        .requireValue;
    final int pageSize = ref.read(libraryComicsTabPageSizeProvider);
    return _pagination.fetchPage<ComicBrowseViewObject>(
      pageSize: pageSize,
      fetch: (request) async {
        final (:page, :suggestions) = await ref
            .read(comicCatalogRepositoryProvider)
            .fetchComicsBrowsePage(
              request: request,
              filter: filter,
              grouping: filters.grouping,
              sortOption: filters.sortOption,
            );
        onSuggestions(suggestions);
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
