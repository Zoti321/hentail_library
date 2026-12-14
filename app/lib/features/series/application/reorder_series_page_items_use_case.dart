import 'package:hentai_library/features/series/domain/series_page_reorder.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

enum SeriesReorderResult { changed, unchanged, conflict, failed }

class ReorderSeriesPageItemsUseCase {
  const ReorderSeriesPageItemsUseCase({
    required this._repository,
    required this._events,
  });

  final SeriesRepository _repository;
  final DomainEventPublisher _events;

  Future<SeriesReorderResult> call({
    required String seriesId,
    required int page,
    required int pageSize,
    required List<String> pageComicIds,
    required int oldIndex,
    required int newIndex,
  }) async {
    final List<String> ids = List<String>.unmodifiable(pageComicIds);
    if (seriesId.trim().isEmpty ||
        page < 1 ||
        pageSize < 1 ||
        ids.length < 2 ||
        ids.length > pageSize ||
        ids.any((String id) => id.trim().isEmpty) ||
        oldIndex < 0 ||
        oldIndex >= ids.length ||
        newIndex < 0 ||
        newIndex > ids.length ||
        newIndex == oldIndex ||
        newIndex == oldIndex + 1) {
      return SeriesReorderResult.unchanged;
    }
    try {
      final List<String> fullIds = await _repository.listOrderedComicIds(
        seriesId,
      );
      final int start = (page - 1) * pageSize;
      if (ids.length != pageSize && start + ids.length != fullIds.length) {
        return SeriesReorderResult.conflict;
      }
      final List<String>? next = spliceSeriesPageReorder(
        fullOrderedIds: fullIds,
        pageStart: start,
        pageItems: ids,
        oldIndex: oldIndex,
        newIndex: newIndex,
      );
      if (next == null ||
          !await _repository.setSeriesItemsOrderChecked(
            seriesId: seriesId,
            expectedComicIds: fullIds,
            orderedComicIds: next,
          )) {
        return SeriesReorderResult.conflict;
      }
    } on Object {
      return SeriesReorderResult.failed;
    }
    _events.publish(
      const LibraryCatalogChanged(CatalogChangeSource.libraryAdmin),
    );
    return SeriesReorderResult.changed;
  }
}
