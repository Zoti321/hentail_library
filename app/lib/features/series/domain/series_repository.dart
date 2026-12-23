import 'package:hentai_library/features/series/domain/value_objects/serialization_status.dart';
import 'package:hentai_library/features/series/domain/library_series_grouping.dart';
import 'package:hentai_library/features/series/domain/library_series_filter.dart';
import 'package:hentai_library/features/series/domain/library_series_sort_option.dart';
import 'package:hentai_library/features/series/domain/series.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/domain/models/value_objects/paged_result.dart';
import 'package:hentai_library/features/series/domain/series_comic_page_item.dart';
import 'package:hentai_library/features/series/domain/value_objects/series_comics_metadata.dart';
import 'package:hentai_library/shared/domain/models/value_objects/series_item_membership.dart';
import 'package:hentai_library/shared/domain/reading/series_reading_context.dart';

/// Series 仓储：文件夹 sync 自动生成；用户可编辑连载状态与计划总卷数。
abstract class SeriesRepository {
  Future<int> countAll();

  Future<PagedResult<Series>> fetchPage({
    required PageRequest request,
    required LibrarySeriesFilter filter,
    required LibrarySeriesGrouping grouping,
    required LibrarySeriesSortOption sortOption,
  });

  /// 库浏览列表瘦投影（不传成员 items）。
  ///
  /// record 形状被壳的 `SeriesBrowseViewObject` typedef 镜像（ADR-0040）。
  Future<
    ({
      PagedResult<
        ({String id, String name, int volumeCount, String? searchSnippet})
      >
      page,
      List<({String kind, String label, String? replacementQuery})> suggestions,
    })
  >
  fetchBrowsePage({
    required PageRequest request,
    required LibrarySeriesFilter filter,
    required LibrarySeriesGrouping grouping,
    required LibrarySeriesSortOption sortOption,
  });

  Future<Series?> findById(String seriesId);

  /// 按 comicId 反查成员归属（所属 series + 排序值与锁）；无归属返回 null。
  Future<SeriesItemMembership?> findMembershipByComicId(String comicId);

  /// 按 comicId 派生 Series reading context；无归属返回 null。
  Future<SeriesReadingContext?> getReadingContextByComicId(String comicId);

  Future<PagedResult<SeriesComicPageItem>> fetchComicsPage({
    required String seriesId,
    required PageRequest request,
  });

  Future<void> updateSeriesItemSortOrder({
    required String seriesId,
    required String comicId,
    required double sortOrder,
  });

  Future<void> setSeriesItemSortOrderLocked({
    required String seriesId,
    required String comicId,
    required bool locked,
  });

  /// 系列成员 comicId 完整有序（可见 comic，按 sort_order）。
  Future<List<String>> listOrderedComicIds(String seriesId);

  /// 按完整新序批量重排并全员加锁（ADR-0006）。
  Future<void> setSeriesItemsOrder({
    required String seriesId,
    required List<String> orderedComicIds,
  });

  /// Returns false if the complete order changed since it was read.
  Future<bool> setSeriesItemsOrderChecked({
    required String seriesId,
    required List<String> expectedComicIds,
    required List<String> orderedComicIds,
  });

  Future<SeriesComicsMetadata> fetchComicsMetadata(String seriesId);

  Future<void> updateUserMeta({
    required String seriesId,
    String? name,
    SerializationStatus? serializationStatus,
    int? totalCount,
    bool clearTotalCount = false,
  });

  Future<void> setMetaLocks({
    required String seriesId,
    bool? name,
    bool? serializationStatus,
    bool? totalCount,
  });

  Future<List<Series>> searchByKeyword({
    required String keyword,
    required String libraryId,
  });

  Future<List<Series>> searchByMetadataExpression({
    required Set<String> mustInclude,
    required Set<String> optionalOr,
    required Set<String> mustExclude,
    required String libraryId,
  });
}
