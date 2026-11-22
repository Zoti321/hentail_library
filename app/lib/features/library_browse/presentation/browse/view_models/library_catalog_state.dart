import 'package:hentai_library/features/comic/domain/value_objects/browse_search_suggestion.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';

/// 漫画 Tab 目录列表状态（持 [ComicBrowseViewObject]，不持完整 Comic 聚合）。
class LibraryComicsCatalogState {
  const LibraryComicsCatalogState({
    required this.items,
    required this.pagination,
    required this.filterQuery,
    required this.hasReceivedFirstEmit,
    required this.isComicTableEmpty,
    this.showPagination = true,
    this.suggestions = const <BrowseSearchSuggestion>[],
  });

  final List<ComicBrowseViewObject> items;
  final LibraryPagination pagination;
  final String filterQuery;
  final bool hasReceivedFirstEmit;
  final bool isComicTableEmpty;
  final bool showPagination;
  final List<BrowseSearchSuggestion> suggestions;

  int get displayedCount => pagination.totalCount;
}

/// 系列 Tab 目录列表状态（持 [SeriesBrowseViewObject]，不持完整 Series 聚合）。
class LibrarySeriesCatalogState {
  const LibrarySeriesCatalogState({
    required this.items,
    required this.pagination,
    required this.filterQuery,
    required this.isSeriesTableEmpty,
    this.showPagination = true,
    this.suggestions = const <BrowseSearchSuggestion>[],
  });

  final List<SeriesBrowseViewObject> items;
  final LibraryPagination pagination;
  final String filterQuery;
  final bool isSeriesTableEmpty;
  final bool showPagination;
  final List<BrowseSearchSuggestion> suggestions;

  int get displayedCount => pagination.totalCount;
}
