import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';

/// Whether `_load` can skip full-table [countAll] for empty-library copy.
///
/// Keyword reloads that already prove the table is non-empty (`filteredTotal > 0`)
/// or that already know [previousIsTableEmpty] do not need another round-trip.
bool shouldSkipTableCountAll({
  required String? filterQuery,
  required int filteredTotalCount,
  required bool? previousIsTableEmpty,
}) {
  final String keyword = (filterQuery ?? '').trim();
  if (keyword.isEmpty) {
    return false;
  }
  if (filteredTotalCount > 0) {
    return true;
  }
  return previousIsTableEmpty != null;
}

/// Resolve `is*TableEmpty` after a conditional [countAll].
bool resolveIsTableEmpty({
  required bool hasReceivedFirstEmit,
  required bool skippedCountAll,
  required int? tableTotalCount,
  required int filteredTotalCount,
  required bool? previousIsTableEmpty,
}) {
  if (!hasReceivedFirstEmit) {
    return false;
  }
  if (!skippedCountAll) {
    return (tableTotalCount ?? 0) == 0;
  }
  if (filteredTotalCount > 0) {
    return false;
  }
  return previousIsTableEmpty ?? false;
}

/// Comics catalog snapshot aligned to the current comics keyword intent.
LibraryComicsCatalogState? stableComicsCatalogForKeyword(
  AsyncValue<LibraryComicsCatalogState> catalogAsync,
  String expectedKeyword,
) {
  return stableCatalogSnapshot(
    catalogAsync,
    expectedFilterQuery: expectedKeyword,
    readFilterQuery: (LibraryComicsCatalogState state) => state.filterQuery,
  );
}

/// Series catalog snapshot aligned to the current series keyword intent.
LibrarySeriesCatalogState? stableSeriesCatalogForKeyword(
  AsyncValue<LibrarySeriesCatalogState> catalogAsync,
  String expectedKeyword,
) {
  return stableCatalogSnapshot(
    catalogAsync,
    expectedFilterQuery: expectedKeyword,
    readFilterQuery: (LibrarySeriesCatalogState state) => state.filterQuery,
  );
}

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
  final LibraryComicsCatalogState? snapshot = stableComicsCatalogForKeyword(
    ref.watch(libraryComicsCatalogControllerProvider),
    keyword,
  );
  return snapshot?.displayedCount;
});

/// 与当前 series 关键词一致的结果数；重载且快照过期时为 `null`。
final libraryDisplayedSeriesCountProvider = Provider<int?>((Ref ref) {
  final String keyword = ref.watch(
    libraryQueryIntentProvider.select(
      (LibraryQueryIntent intent) => intent.seriesKeyword,
    ),
  );
  final LibrarySeriesCatalogState? snapshot = stableSeriesCatalogForKeyword(
    ref.watch(librarySeriesCatalogControllerProvider),
    keyword,
  );
  return snapshot?.displayedCount;
});
