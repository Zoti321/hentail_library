import 'package:hentai_library/features/series/application/reorder_series_page_items_use_case.dart';
import 'package:hentai_library/features/series/domain/series_page_reorder.dart';
import 'package:hentai_library/features/series/presentation/providers/series_reorder_providers.dart';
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

  SeriesDetailComicsCatalogState? _pending;
  bool _committed = false;

  @override
  Future<SeriesDetailComicsCatalogState> build(String seriesId) async {
    final int size = ref.watch(seriesDetailActivePageSizeProvider);
    ref.watch(
      libraryRevisionStateProvider.select(
        (LibraryRevisionState s) => s.revision,
      ),
    );
    _pagination.syncQueryKey((seriesId, size));
    if (_pending != null && _pending!.pageSize != size) {
      _pending = null;
      _committed = false;
    }
    final previous = state.value;
    final repo = ref.read(seriesRepoProvider);
    final requestRef = ref;
    int target = _pagination.pageIndex;
    try {
      while (true) {
        final PagedResult<SeriesComicPageItem> page = await repo
            .fetchComicsPage(
              seriesId: seriesId,
              request: pageRequest(page: target, pageSize: size),
            );
        if (!requestRef.mounted) throw StateError('Superseded page request');
        final pending = _pending;
        if (pending != null && !_committed) {
          return (previous ?? pending).mergeDetails(page.items, saving: true);
        }
        final int last = page.totalPages < 1 ? 1 : page.totalPages;
        if (target > last && page.page != last) {
          target = last;
          continue;
        }
        _pagination.setPage(page.page.clamp(1, last));
        _pending = null;
        _committed = false;
        return SeriesDetailComicsCatalogState(
          items: page.items,
          pageSize: size,
          pagination: LibraryPagination(
            page: _pagination.pageIndex,
            totalPages: last,
            totalCount: page.totalCount,
            isLoading: false,
          ),
        );
      }
    } on Object {
      if (!requestRef.mounted) rethrow;
      if (_pending != null && !_committed) return previous ?? _pending!;
      final fallback =
          previous ??
          SeriesDetailComicsCatalogState(
            items: const [],
            pageSize: size,
            pagination: const LibraryPagination(
              page: 1,
              totalPages: 1,
              totalCount: 0,
              isLoading: false,
            ),
          );
      final bool saved =
          _committed || fallback.failure == SeriesPageFailure.afterCommit;
      _pending = null;
      _committed = false;
      return fallback.withItems(
        fallback.items,
        failure: saved ? SeriesPageFailure.afterCommit : SeriesPageFailure.load,
      );
    }
  }

  Future<SeriesReorderResult> reorder(
    SeriesDetailComicsCatalogState source,
    int from,
    int to,
  ) async {
    if (_pending != null ||
        state.isLoading ||
        !identical(state.value, source) ||
        source.failure != null) {
      return SeriesReorderResult.unchanged;
    }
    final next = reorderSeriesPage(source.items, from, to);
    if (next == null || identical(next, source.items)) {
      return SeriesReorderResult.unchanged;
    }
    final command = ref.read(reorderSeriesPageItemsUseCaseProvider);
    final optimistic = source.withItems(next, saving: true);
    _pending = optimistic;
    state = AsyncData(optimistic);
    final result = await command(
      seriesId: seriesId,
      page: source.pagination.page,
      pageSize: source.pageSize,
      pageComicIds: [for (final item in source.items) item.comic.comicId],
      oldIndex: from,
      newIndex: to,
    );
    if (!ref.mounted || !identical(_pending, optimistic)) return result;
    if (result == SeriesReorderResult.changed) {
      _committed = true;
      reloadKeepingPage();
    } else {
      _pending = null;
      state = AsyncData(
        source.mergeDetails(state.value?.items ?? [], saving: false),
      );
      if (result == SeriesReorderResult.conflict) reloadKeepingPage();
    }
    return result;
  }

  void setPage(int page) {
    if (_pending == null && _pagination.setPage(page)) {
      ref.invalidateSelf();
    }
  }

  /// 以当前已加载的总页数为界；目录尚未加载时忽略。
  void jump(PageJump jump) {
    final int? totalPages = state.value?.pagination.totalPages;
    if (_pending == null &&
        totalPages != null &&
        _pagination.jump(jump, totalPages)) {
      ref.invalidateSelf();
    }
  }

  void refresh() {
    if (_pending != null) return;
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
