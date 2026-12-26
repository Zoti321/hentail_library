import 'package:eromi/infrastructure/frb/chip_browse_frb.dart';
import 'package:eromi/features/comic/infrastructure/comic_reading_status_repository_impl.dart';
import 'package:eromi/features/comic/domain/value_objects/content_rating.dart';
import 'package:eromi/infrastructure/frb/resource_type_frb_wire.dart';
import 'package:eromi/features/comic/domain/value_objects/library_comic_filter.dart';
import 'package:eromi/features/comic/domain/value_objects/library_comic_sort_option.dart';
import 'package:eromi/features/comic/infrastructure/comic_entity_mapper.dart';
import 'package:eromi/features/comic/domain/comic.dart';
import 'package:eromi/features/comic/domain/value_objects/library_author_pick.dart';
import 'package:eromi/features/comic/domain/value_objects/library_tag_pick.dart';
import 'package:eromi/shared/domain/models/value_objects/page_request.dart';
import 'package:eromi/shared/domain/models/value_objects/paged_result.dart';
import 'package:eromi/src/rust/api/comic.dart' as rust;

rust.ComicFilterDto mapLibraryFilter(LibraryComicFilter filter) {
  return rust.ComicFilterDto(
    chips: mapChipBrowse(filter.chips),
    showR18: filter.showR18,
    query: filter.query,
    resourceTypes:
        filter.resourceTypes?.map(mapResourceType).toList() ?? const <String>[],
    contentRatings:
        filter.contentRatings?.map((ContentRating e) => e.name).toList() ??
        const <String>[],
    tagsAll: _mapTagPicks(filter.tagsAll),
    tagsAny: _mapTagPicks(filter.tagsAny),
    tagsExclude: _mapTagPicks(filter.tagsExclude),
    authorsAll: _mapAuthorPicks(filter.authorsAll),
    authorsAny: _mapAuthorPicks(filter.authorsAny),
    authorsExclude: _mapAuthorPicks(filter.authorsExclude),
    languages: _mapStringSet(filter.languages),
    parodiesAll: _mapStringSet(filter.parodiesAll),
    parodiesAny: _mapStringSet(filter.parodiesAny),
    parodiesExclude: _mapStringSet(filter.parodiesExclude),
    charactersAll: _mapStringSet(filter.charactersAll),
    charactersAny: _mapStringSet(filter.charactersAny),
    charactersExclude: _mapStringSet(filter.charactersExclude),
    needsMetadataOnly: filter.needsMetadataOnly,
    readingStatus: filter.readingStatus == null
        ? null
        : mapComicReadingStatus(filter.readingStatus!),
    libraryId: filter.libraryId,
  );
}

List<String> _mapTagPicks(Set<LibraryTagPick>? picks) {
  if (picks == null || picks.isEmpty) {
    return const <String>[];
  }
  return picks
      .map((LibraryTagPick pick) => pick.name.trim().toLowerCase())
      .where((String name) => name.isNotEmpty)
      .toList();
}

List<String> _mapStringSet(Set<String>? items) {
  if (items == null || items.isEmpty) {
    return const <String>[];
  }
  return items
      .map((String s) => s.trim().toLowerCase())
      .where((String s) => s.isNotEmpty)
      .toList();
}

List<String> _mapAuthorPicks(Set<LibraryAuthorPick>? picks) {
  if (picks == null || picks.isEmpty) {
    return const <String>[];
  }
  return picks.map((LibraryAuthorPick pick) => '${pick.id}').toList();
}

rust.PageRequestDto mapPageRequest(PageRequest request) {
  return rust.PageRequestDto(page: request.page, pageSize: request.pageSize);
}

rust.ComicSortOptionDto mapSortOption(LibraryComicSortOption sortOption) {
  return rust.ComicSortOptionDto(
    field: mapSortField(sortOption.field),
    descending: sortOption.descending,
  );
}

rust.ComicSortFieldDto mapSortField(LibraryComicSortField field) {
  return switch (field) {
    LibraryComicSortField.title => rust.ComicSortFieldDto.title,
    LibraryComicSortField.createdAt => rust.ComicSortFieldDto.createdAt,
    LibraryComicSortField.lastUpdatedAt => rust.ComicSortFieldDto.lastUpdatedAt,
    LibraryComicSortField.publishedAt => rust.ComicSortFieldDto.publishedAt,
    LibraryComicSortField.readAt => rust.ComicSortFieldDto.readAt,
    LibraryComicSortField.fileSize => rust.ComicSortFieldDto.fileSize,
    LibraryComicSortField.pageCount => rust.ComicSortFieldDto.pageCount,
  };
}

PagedResult<Comic> mapPagedResult(rust.PagedComicResultDto page) {
  return PagedResult<Comic>(
    items: page.items.map(mapRustComic).toList(),
    totalCount: page.totalCount.toInt(),
    page: page.page,
    pageSize: page.pageSize,
  );
}

rust.ComicFilterDto unrestrictedListFilter() {
  return const rust.ComicFilterDto(
    showR18: true,
    resourceTypes: <String>[],
    contentRatings: <String>[],
    tagsAll: <String>[],
    tagsAny: <String>[],
    tagsExclude: <String>[],
    authorsAll: <String>[],
    authorsAny: <String>[],
    authorsExclude: <String>[],
    languages: <String>[],
    parodiesAll: <String>[],
    parodiesAny: <String>[],
    parodiesExclude: <String>[],
    charactersAll: <String>[],
    charactersAny: <String>[],
    charactersExclude: <String>[],
    needsMetadataOnly: false,
  );
}
