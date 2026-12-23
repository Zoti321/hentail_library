import 'package:hentai_library/features/series/domain/series_comic_page_item.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';

enum SeriesPageFailure { load, afterCommit }

class SeriesDetailComicsCatalogState {
  const SeriesDetailComicsCatalogState({
    required this.items,
    required this.pagination,
    required this.pageSize,
    this.saving = false,
    this.failure,
  });

  final List<SeriesComicPageItem> items;
  final LibraryPagination pagination;
  final int pageSize;
  final bool saving;
  final SeriesPageFailure? failure;

  SeriesDetailComicsCatalogState withItems(
    List<SeriesComicPageItem> ordered, {
    bool saving = false,
    SeriesPageFailure? failure,
  }) => SeriesDetailComicsCatalogState(
    items: ordered,
    pagination: pagination,
    pageSize: pageSize,
    saving: saving,
    failure: failure,
  );

  /// A concurrent refresh may update card details but cannot decide the write.
  SeriesDetailComicsCatalogState mergeDetails(
    List<SeriesComicPageItem> incoming, {
    required bool saving,
  }) {
    final byId = {for (final item in incoming) item.comic.comicId: item};
    return withItems([
      for (final item in items) byId[item.comic.comicId] ?? item,
    ], saving: saving);
  }
}
