import 'package:hentai_library/features/series/domain/series_page_reorder.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// 页内拖拽落库：splice 当前页序进完整有序列表后调用 [SeriesRepository.setSeriesItemsOrder]。
///
/// 成功后发布 [LibraryCatalogChanged]。页集合与服务端切片不一致时返回 false（不写库）。
class ReorderSeriesPageItemsUseCase {
  const ReorderSeriesPageItemsUseCase({
    required this._repository,
    required this._events,
  });

  final SeriesRepository _repository;
  final DomainEventPublisher _events;

  Future<bool> call({
    required String seriesId,
    required int page,
    required int pageSize,
    required List<String> pageComicIds,
    required int oldIndex,
    required int newIndex,
  }) async {
    if (page < 1 || pageSize < 1 || pageComicIds.length < 2) {
      return false;
    }

    final List<String> fullIds = await _repository.listOrderedComicIds(
      seriesId,
    );
    final int pageStart = (page - 1) * pageSize;
    final List<String>? next = spliceSeriesPageReorder(
      fullOrderedIds: fullIds,
      pageStart: pageStart,
      pageItems: pageComicIds,
      oldIndex: oldIndex,
      newIndex: newIndex,
    );
    if (next == null || _listEquals(next, fullIds)) {
      return false;
    }

    await _repository.setSeriesItemsOrder(
      seriesId: seriesId,
      orderedComicIds: next,
    );
    _events.publish(
      const LibraryCatalogChanged(CatalogChangeSource.libraryAdmin),
    );
    return true;
  }
}

bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
