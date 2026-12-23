import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_jump.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_page_size_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'library_page_facade_notifier.g.dart';

/// 页码为 null 表示对应 Tab 的目录尚未加载出首帧。
typedef LibraryPageFacadeState = ({
  LibraryDisplayTarget displayTarget,
  String keyword,
  bool isFilterSortCustomized,
  int? comicsPage,
  int? seriesPage,
  int comicsPageSize,
  int seriesPageSize,
});

/// 列表内容整体换页（切 Tab、翻页、改每页数量、换关键词）时回到顶部；
/// 目录首帧加载或重载间隙（页码为 null）不算换页。
bool libraryPageShouldScrollToTop(
  LibraryPageFacadeState? previous,
  LibraryPageFacadeState next,
) {
  if (previous == null) {
    return false;
  }
  bool pageTurned(int? before, int? after) =>
      before != null && after != null && before != after;
  return previous.displayTarget != next.displayTarget ||
      previous.keyword != next.keyword ||
      pageTurned(previous.comicsPage, next.comicsPage) ||
      pageTurned(previous.seriesPage, next.seriesPage) ||
      previous.comicsPageSize != next.comicsPageSize ||
      previous.seriesPageSize != next.seriesPageSize;
}

/// 库页 Facade：View 的统一订阅与命令入口。
///
/// 只做命令转发与聚合 watch；查询意图、筛选、分页加载仍由各子 Notifier 负责。
@riverpod
class LibraryPageFacadeNotifier extends _$LibraryPageFacadeNotifier {
  @override
  LibraryPageFacadeState build() {
    final LibraryQueryIntent intent = ref.watch(libraryQueryIntentProvider);
    // 只 watch 活跃 Tab 的目录页码，避免首屏双 catalog 同时冷启动。
    final int? comicsPage = intent.displayTarget == LibraryDisplayTarget.comics
        ? ref.watch(
            libraryComicsCatalogControllerProvider.select(
              (AsyncValue<LibraryComicsCatalogState> async) =>
                  async.value?.pagination.page,
            ),
          )
        : null;
    final int? seriesPage = intent.displayTarget == LibraryDisplayTarget.series
        ? ref.watch(
            librarySeriesCatalogControllerProvider.select(
              (AsyncValue<LibrarySeriesCatalogState> async) =>
                  async.value?.pagination.page,
            ),
          )
        : null;
    return (
      displayTarget: intent.displayTarget,
      keyword: intent.activeKeyword,
      isFilterSortCustomized: ref.watch(
        libraryActiveFilterSortIsCustomizedProvider,
      ),
      comicsPage: comicsPage,
      seriesPage: seriesPage,
      comicsPageSize: ref.watch(libraryComicsTabPageSizeProvider),
      seriesPageSize: ref.watch(librarySeriesTabPageSizeProvider),
    );
  }

  void selectDisplayTarget(LibraryDisplayTarget target) {
    ref.read(libraryQueryIntentProvider.notifier).setDisplayTarget(target);
  }

  /// 写入当前 Tab 关键词；[debounce] 默认 true（连续输入只保留最后一次）。
  ///
  /// 库页搜索框请用 [commitKeyword] / [clearActiveKeyword]，勿依赖本方法的防抖默认值。
  void setKeyword(String? keyword, {bool debounce = true}) {
    ref
        .read(libraryQueryIntentProvider.notifier)
        .setFilterQuery(keyword, debounce: debounce);
  }

  /// 回车提交：立即写入（trim），取消挂起的防抖。
  void commitKeyword(String keyword) {
    ref.read(libraryQueryIntentProvider.notifier).commitKeyword(keyword);
  }

  /// 清除钮 / 显式清空：立即清当前 Tab 关键词。
  void clearActiveKeyword() {
    ref.read(libraryQueryIntentProvider.notifier).clearKeyword();
  }

  Future<void> clearFilters() => switch (state.displayTarget) {
    LibraryDisplayTarget.comics =>
      ref.read(activeLibraryComicFiltersNotifierProvider).clearFilters(),
    LibraryDisplayTarget.series =>
      ref.read(activeLibrarySeriesFiltersNotifierProvider).clearFilters(),
  };

  /// 重置当前 Tab 的筛选与排序；[clearKeyword] 为 true 时同时清空关键词。
  Future<void> resetFilters({bool clearKeyword = false}) async {
    final LibraryQueryIntentNotifier intent = ref.read(
      libraryQueryIntentProvider.notifier,
    );
    if (clearKeyword) {
      intent.clearKeyword();
    }
    switch (state.displayTarget) {
      case LibraryDisplayTarget.comics:
        await ref.read(activeLibraryComicFiltersNotifierProvider).resetAll();
      case LibraryDisplayTarget.series:
        await ref.read(activeLibrarySeriesFiltersNotifierProvider).resetAll();
    }
  }

  /// 作用于当前 Tab；不在可选项内的值回落为默认值。
  Future<void> setPageSize(int pageSize) {
    return ref
        .read(activeLibraryTabPageSizeNotifierProvider)
        .setPageSize(state.displayTarget, pageSize);
  }

  /// 直接跳到指定页（1-based）；越界或未变化时为 no-op。
  void setPage(LibraryDisplayTarget target, int page) {
    switch (target) {
      case LibraryDisplayTarget.comics:
        ref.read(libraryComicsCatalogControllerProvider.notifier).setPage(page);
      case LibraryDisplayTarget.series:
        ref.read(librarySeriesCatalogControllerProvider.notifier).setPage(page);
    }
  }

  /// 越界跳转（如末页再下一页）为 no-op；目录未加载时忽略。
  void jumpPage(LibraryDisplayTarget target, PageJump jump) {
    switch (target) {
      case LibraryDisplayTarget.comics:
        ref.read(libraryComicsCatalogControllerProvider.notifier).jump(jump);
      case LibraryDisplayTarget.series:
        ref.read(librarySeriesCatalogControllerProvider.notifier).jump(jump);
    }
  }
}
