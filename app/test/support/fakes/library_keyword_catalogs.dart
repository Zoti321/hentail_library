import 'dart:async';

import 'package:eromi/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:eromi/features/comic/public/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/series/domain/library_series_grouping.dart';
import 'package:eromi/features/series/domain/library_series_filter.dart';
import 'package:eromi/features/series/domain/library_series_sort_option.dart';
import 'package:eromi/shared/domain/models/value_objects/page_request.dart';
import 'package:eromi/shared/domain/models/value_objects/paged_result.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:eromi/features/comic/domain/repositories/comic_catalog_repository.dart';
import 'package:eromi/features/comic/presentation/providers/comic_repository_providers.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/series_browse_view_object.dart';
import 'package:eromi/features/series/domain/series_repository.dart';
import 'package:eromi/features/series/public/providers/series_repository_providers.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:eromi/shared/presentation/providers/catalog_state_providers.dart';
import 'package:eromi/features/comic/presentation/providers/comic_cover_providers.dart';
import 'package:eromi/features/series/presentation/providers/series_cover_providers.dart';
import 'package:eromi/shared/domain/thumbnail/series_cover_source.dart';
import 'package:eromi/shared/ui/models/comic_cover_state.dart';

import '../../features/library_browse/presentation/browse/view_models/support/fake_library_browse_shell_preferences_repository.dart';

class _Preferences extends FakeLibraryBrowseShellPreferencesRepository {
  @override
  Future<void> resetComicFilters(
    String libraryId, {
    bool keepGroupingAndSort = false,
  }) async {}
}

class _Cover extends ComicCover {
  @override
  ComicCoverState build(String comicId) => const ComicCoverNoCover();
}

class KeywordCatalogs {
  final comics = <(String?, String?, int)>[];
  final series = <(String?, String?, int)>[];
  Completer<void>? pendingB;

  List<Override> get overrides => [
    libraryRevisionThrottleBusyStateProvider.overrideWithValue(false),
    libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
      _Preferences(),
    ),
    comicCatalogRepositoryProvider.overrideWithValue(_Comics(this)),
    seriesRepoProvider.overrideWithValue(_Series(this)),
    for (final id in ['a', 'b', 'lib-a']) ...[
      comicCoverProvider(id).overrideWith(_Cover.new),
      seriesCoverSourceProvider(id)
          .overrideWith((ref) async => const SeriesCoverMissing()),
    ],
  ];

  Future<PagedResult<T>> page<T>(
    PageRequest request,
    String? id,
    String? query,
    T item,
  ) async {
    if (id == 'b' && pendingB != null) await pendingB!.future;
    final empty = id == 'empty' || query == 'missing' || id == null;
    return PagedResult<T>(
      items: empty ? [] : [item],
      page: request.page,
      pageSize: request.pageSize,
      totalCount: empty ? 0 : 1,
    );
  }
}

class _Comics extends Fake implements ComicCatalogRepository {
  _Comics(this.catalogs);
  final KeywordCatalogs catalogs;

  @override
  Future<
    ({
      PagedResult<ComicBrowseViewObject> page,
      List<BrowseSearchSuggestion> suggestions,
    })
  >
  fetchComicsBrowsePage({
    required PageRequest request,
    required LibraryComicFilter filter,
    required LibraryComicGrouping grouping,
    required LibraryComicSortOption sortOption,
  }) async {
    final id = filter.libraryId;
    catalogs.comics.add((id, filter.query, request.page));
    return (
      page: await catalogs.page<ComicBrowseViewObject>(
        request,
        id,
        filter.query,
        (
          comicId: '$id',
          title: 'Comic $id ${filter.query ?? 'all'}',
          pageCount: 1,
          path: '/$id',
          groupChipName: null,
          tagNames: const [],
          searchSnippet: null,
        ),
      ),
      suggestions: const <BrowseSearchSuggestion>[],
    );
  }
}

class _Series extends Fake implements SeriesRepository {
  _Series(this.catalogs);
  final KeywordCatalogs catalogs;

  @override
  Future<
    ({
      PagedResult<SeriesBrowseViewObject> page,
      List<({String kind, String label, String? replacementQuery})> suggestions,
    })
  >
  fetchBrowsePage({
    required PageRequest request,
    required LibrarySeriesFilter filter,
    required LibrarySeriesGrouping grouping,
    required LibrarySeriesSortOption sortOption,
  }) async {
    final id = filter.libraryId;
    catalogs.series.add((id, filter.query, request.page));
    return (
      page: await catalogs.page<SeriesBrowseViewObject>(
        request,
        id,
        filter.query,
        (
          id: '$id',
          name: 'Series $id ${filter.query ?? 'all'}',
          volumeCount: 1,
          searchSnippet: null,
        ),
      ),
      suggestions:
          const <({String kind, String label, String? replacementQuery})>[],
    );
  }
}
