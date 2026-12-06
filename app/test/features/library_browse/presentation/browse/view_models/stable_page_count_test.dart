import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_browse_view_object.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:test/test.dart';

LibraryComicsCatalogState _catalog({
  int comicCount = 42,
  String filterQuery = '',
}) {
  return LibraryComicsCatalogState(
    items: const <ComicBrowseViewObject>[],
    pagination: LibraryPagination(
      page: 1,
      totalPages: 1,
      totalCount: comicCount,
      isLoading: false,
    ),
    filterQuery: filterQuery,
    hasReceivedFirstEmit: true,
    isComicTableEmpty: false,
  );
}

int _readComicCount(LibraryComicsCatalogState state) => state.displayedCount;

String _readFilterQuery(LibraryComicsCatalogState state) => state.filterQuery;

AsyncValue<LibraryComicsCatalogState> _loadingWithPrevious(
  LibraryComicsCatalogState previous,
) {
  // riverpod marks copyWithPrevious @internal; still the supported way
  // to build AsyncLoading that retains prior data for this selector.
  // ignore: invalid_use_of_internal_member
  return AsyncLoading<LibraryComicsCatalogState>().copyWithPrevious(
    AsyncData<LibraryComicsCatalogState>(previous),
  );
}

void main() {
  test('stableCatalogSnapshot keeps previous catalog during reload', () {
    final LibraryComicsCatalogState loaded = _catalog();

    expect(
      stableCatalogSnapshot(AsyncData<LibraryComicsCatalogState>(loaded)),
      loaded,
    );
    expect(stableCatalogSnapshot(_loadingWithPrevious(loaded)), loaded);
    expect(
      stableCatalogSnapshot(const AsyncLoading<LibraryComicsCatalogState>()),
      isNull,
    );
  });

  test('stableCatalogDisplayedCount keeps previous total during reload', () {
    final LibraryComicsCatalogState loaded = _catalog();

    expect(
      stableCatalogDisplayedCount(
        AsyncData<LibraryComicsCatalogState>(loaded),
        readCount: _readComicCount,
      ),
      42,
    );
    expect(
      stableCatalogDisplayedCount(
        const AsyncLoading<LibraryComicsCatalogState>(),
        readCount: _readComicCount,
      ),
      isNull,
    );
  });

  test('stale filterQuery snapshot is discarded after keyword commit', () {
    final LibraryComicsCatalogState unfiltered = _catalog(comicCount: 632);
    final AsyncValue<LibraryComicsCatalogState> reloading =
        _loadingWithPrevious(unfiltered);

    expect(
      stableCatalogSnapshot(
        reloading,
        expectedFilterQuery: '群交',
        readFilterQuery: _readFilterQuery,
      ),
      isNull,
    );
    expect(
      stableCatalogDisplayedCount(
        reloading,
        expectedFilterQuery: '群交',
        readFilterQuery: _readFilterQuery,
        readCount: _readComicCount,
      ),
      isNull,
    );
  });

  test('settled empty search exposes zero count for match label', () {
    final LibraryComicsCatalogState empty = _catalog(
      comicCount: 0,
      filterQuery: 'zzznomatch',
    );
    expect(
      stableCatalogDisplayedCount(
        AsyncData<LibraryComicsCatalogState>(empty),
        expectedFilterQuery: 'zzznomatch',
        readFilterQuery: _readFilterQuery,
        readCount: _readComicCount,
      ),
      0,
    );
    expect(
      stableCatalogSnapshot(
        AsyncData<LibraryComicsCatalogState>(empty),
        expectedFilterQuery: 'zzznomatch',
        readFilterQuery: _readFilterQuery,
      )?.items,
      isEmpty,
    );
  });

  test('catalogAsyncIsPending distinguishes reload from settled error', () {
    final LibraryComicsCatalogState loaded = _catalog();
    expect(
      catalogAsyncIsPending(AsyncData<LibraryComicsCatalogState>(loaded)),
      isFalse,
    );
    expect(catalogAsyncIsPending(_loadingWithPrevious(loaded)), isTrue);
    expect(
      catalogAsyncIsPending(
        AsyncError<LibraryComicsCatalogState>(
          StateError('fetch failed'),
          StackTrace.empty,
        ),
      ),
      isFalse,
    );
  });

  test(
    'shouldSkipTableCountAll only for keyword loads with known emptiness',
    () {
      expect(
        shouldSkipTableCountAll(
          filterQuery: null,
          filteredTotalCount: 0,
          previousIsTableEmpty: false,
        ),
        isFalse,
      );
      expect(
        shouldSkipTableCountAll(
          filterQuery: 'foo',
          filteredTotalCount: 3,
          previousIsTableEmpty: null,
        ),
        isTrue,
      );
      expect(
        shouldSkipTableCountAll(
          filterQuery: 'foo',
          filteredTotalCount: 0,
          previousIsTableEmpty: false,
        ),
        isTrue,
      );
      expect(
        shouldSkipTableCountAll(
          filterQuery: 'foo',
          filteredTotalCount: 0,
          previousIsTableEmpty: null,
        ),
        isFalse,
      );
    },
  );

  test('resolveIsTableEmpty preserves previous when countAll skipped', () {
    expect(
      resolveIsTableEmpty(
        hasReceivedFirstEmit: true,
        skippedCountAll: true,
        tableTotalCount: null,
        filteredTotalCount: 0,
        previousIsTableEmpty: false,
      ),
      isFalse,
    );
    expect(
      resolveIsTableEmpty(
        hasReceivedFirstEmit: true,
        skippedCountAll: false,
        tableTotalCount: 0,
        filteredTotalCount: 0,
        previousIsTableEmpty: null,
      ),
      isTrue,
    );
  });

  test('stableComicsCatalogForKeyword drops stale filter snapshots', () {
    final LibraryComicsCatalogState stale = _catalog(filterQuery: '');
    expect(
      stableComicsCatalogForKeyword(
        AsyncData<LibraryComicsCatalogState>(stale),
        'keyword',
      ),
      isNull,
    );
    expect(
      stableComicsCatalogForKeyword(
        AsyncData<LibraryComicsCatalogState>(_catalog(filterQuery: 'keyword')),
        'keyword',
      ),
      isNotNull,
    );
  });
}
