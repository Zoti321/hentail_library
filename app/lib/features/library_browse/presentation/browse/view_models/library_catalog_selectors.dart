import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';

/// 重载期间保留上一次 catalog 快照（库页网格/列表等 UI 使用）。
///
/// 若提供 [expectedFilterQuery]，则丢弃 `filterQuery` 不一致的旧快照，避免
/// `commitKeyword` 后短暂展示未过滤全量条目/计数。
T? stableCatalogSnapshot<T>(
  AsyncValue<T> catalogAsync, {
  String? expectedFilterQuery,
  String Function(T state)? readFilterQuery,
}) {
  bool usable(T state) {
    if (expectedFilterQuery == null || readFilterQuery == null) {
      return true;
    }
    return readFilterQuery(state) == expectedFilterQuery;
  }

  return catalogAsync.when(
    data: (T state) => usable(state) ? state : null,
    loading: () {
      final T? previous = catalogAsync.value;
      if (previous == null || !usable(previous)) {
        return null;
      }
      return previous;
    },
    error: (Object _, StackTrace _) {
      final T? previous = catalogAsync.value;
      if (previous == null || !usable(previous)) {
        return null;
      }
      return previous;
    },
    skipLoadingOnReload: true,
    skipLoadingOnRefresh: true,
  );
}

/// 重载期间保留上一次 catalog 中的展示计数；关键词不一致时返回 `null`（待定）。
int? stableCatalogDisplayedCount<T>(
  AsyncValue<T> catalogAsync, {
  required int Function(T state) readCount,
  String? expectedFilterQuery,
  String Function(T state)? readFilterQuery,
}) {
  final T? snapshot = stableCatalogSnapshot(
    catalogAsync,
    expectedFilterQuery: expectedFilterQuery,
    readFilterQuery: readFilterQuery,
  );
  if (snapshot == null) {
    return null;
  }
  return readCount(snapshot);
}

/// True while the catalog future has not reached data or error yet (incl. reload).
bool catalogAsyncIsPending<T>(AsyncValue<T> catalogAsync) {
  return catalogAsync.isLoading ||
      (!catalogAsync.hasValue && !catalogAsync.hasError);
}

/// 细粒度 UI 选择器：工具条/布局切换等局部组件直接订阅。
final libraryDisplayTargetProvider = Provider<LibraryDisplayTarget>((Ref ref) {
  return ref.watch(
    libraryQueryIntentProvider.select(
      (LibraryQueryIntent state) => state.displayTarget,
    ),
  );
});

/// 当前活跃 Tab 的关键词（工具条等局部 UI）。
final libraryFilterQueryProvider = Provider<String>((Ref ref) {
  return ref.watch(
    libraryQueryIntentProvider.select(
      (LibraryQueryIntent state) => state.activeKeyword,
    ),
  );
});

/// 与当前 comics 关键词一致的结果数；重载且快照过期时为 `null`。
final libraryDisplayedComicCountProvider = Provider<int?>((Ref ref) {
  final String keyword = ref.watch(
    libraryQueryIntentProvider.select(
      (LibraryQueryIntent intent) => intent.comicKeyword,
    ),
  );
  final AsyncValue<LibraryComicsCatalogState> catalogAsync = ref.watch(
    libraryComicsCatalogControllerProvider,
  );
  return stableCatalogDisplayedCount(
    catalogAsync,
    expectedFilterQuery: keyword,
    readFilterQuery: (LibraryComicsCatalogState state) => state.filterQuery,
    readCount: (LibraryComicsCatalogState state) => state.displayedCount,
  );
});

/// 与当前 series 关键词一致的结果数；重载且快照过期时为 `null`。
final libraryDisplayedSeriesCountProvider = Provider<int?>((Ref ref) {
  final String keyword = ref.watch(
    libraryQueryIntentProvider.select(
      (LibraryQueryIntent intent) => intent.seriesKeyword,
    ),
  );
  final AsyncValue<LibrarySeriesCatalogState> catalogAsync = ref.watch(
    librarySeriesCatalogControllerProvider,
  );
  return stableCatalogDisplayedCount(
    catalogAsync,
    expectedFilterQuery: keyword,
    readFilterQuery: (LibrarySeriesCatalogState state) => state.filterQuery,
    readCount: (LibrarySeriesCatalogState state) => state.displayedCount,
  );
});
