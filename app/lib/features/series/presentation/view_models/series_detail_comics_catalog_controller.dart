import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_jump.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/series/domain/series_comic_page_item.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_comics_metadata.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_comics_catalog_state.dart';
import 'package:hentai_library/features/series/presentation/view_models/series_detail_page_size_providers.dart';
import 'package:hentai_library/features/series/public/providers/series_repository_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/catalog_pagination_engine.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';

part 'series_detail_comics_catalog_controller.g.dart';

@Riverpod(keepAlive: true)
class SeriesDetailComicsCatalogController
    extends _$SeriesDetailComicsCatalogController {
  final CatalogPaginationEngine _pagination = CatalogPaginationEngine();

  // Imperative pagination cursor; rendered pagination remains in provider state.
  // ignore: riverpod_lint/avoid_public_notifier_properties
  int get pageIndex => _pagination.pageIndex;

  @override
  Future<SeriesDetailComicsCatalogState> build(String seriesId) async {
    _syncPaginationWithQueryKey(seriesId);
    return _load(seriesId);
  }

  void _syncPaginationWithQueryKey(String seriesId) {
    _pagination.syncQueryKey((
      seriesId,
      ref.watch(seriesDetailActivePageSizeProvider),
    ));
  }

  Future<SeriesDetailComicsCatalogState> _load(String seriesId) async {
    ref.watch(
      libraryRevisionStateProvider.select(
        (LibraryRevisionState state) => state.revision,
      ),
    );

    final int pageSize = ref.read(seriesDetailActivePageSizeProvider);
    final PagedResult<SeriesComicPageItem> page = await _pagination
        .fetchPage<SeriesComicPageItem>(
          pageSize: pageSize,
          fetch: (PageRequest request) => ref
              .read(seriesRepoProvider)
              .fetchComicsPage(seriesId: seriesId, request: request),
        );

    return SeriesDetailComicsCatalogState(
      items: page.items,
      pagination: LibraryPagination(
        page: page.page,
        totalPages: page.totalPages,
        totalCount: page.totalCount,
        isLoading: false,
      ),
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

  /// Reload the current page without resetting pagination to page 1.
  void reloadKeepingPage() {
    ref.invalidateSelf();
  }
}

@Riverpod(keepAlive: true)
Future<SeriesComicsMetadata?> seriesComicsMetadata(
  Ref ref,
  String seriesId,
) async {
  ref.watch(
    libraryRevisionStateProvider.select(
      (LibraryRevisionState state) => state.revision,
    ),
  );
  try {
    return await ref.read(seriesRepoProvider).fetchComicsMetadata(seriesId);
  } on Object {
    return null;
  }
}
