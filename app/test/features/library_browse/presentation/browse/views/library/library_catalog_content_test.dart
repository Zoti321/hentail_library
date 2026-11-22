import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/domain/value_objects/browse_search_suggestion.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_state.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comics_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_catalog_controller.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_catalog_content.dart';
import 'package:hentai_library/l10n/app_localizations_zh.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/ui/catalog/pagination/library_pagination.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../../../support/pump_localized_app.dart';

const LibraryPagination _emptyPage = LibraryPagination(
  page: 1,
  totalPages: 1,
  totalCount: 0,
  isLoading: false,
);

class _FixedQueryIntent extends LibraryQueryIntentNotifier {
  _FixedQueryIntent(this._intent);

  final LibraryQueryIntent _intent;

  @override
  LibraryQueryIntent build() => _intent;
}

class _FixedComicsCatalog extends LibraryComicsCatalogController {
  _FixedComicsCatalog(this._state);

  final LibraryComicsCatalogState _state;

  @override
  Future<LibraryComicsCatalogState> build() async => _state;
}

class _PendingComicsCatalog extends LibraryComicsCatalogController {
  @override
  Future<LibraryComicsCatalogState> build() => Completer<LibraryComicsCatalogState>().future;
}

class _FixedSeriesCatalog extends LibrarySeriesCatalogController {
  _FixedSeriesCatalog(this._state);

  final LibrarySeriesCatalogState _state;

  @override
  Future<LibrarySeriesCatalogState> build() async => _state;
}

class _PendingSeriesCatalog extends LibrarySeriesCatalogController {
  @override
  Future<LibrarySeriesCatalogState> build() => Completer<LibrarySeriesCatalogState>().future;
}

Future<void> _pumpContent(
  WidgetTester tester, {
  required LibraryDisplayTarget target,
  required String keyword,
  List<Override> catalogOverrides = const <Override>[],
}) async {
  configureTestView(tester, const Size(900, 800));
  await pumpLocalizedApp(
    tester,
    home: Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          LibraryCatalogContent(
            target: target,
            viewMode: CatalogViewMode.grid,
            horizontal: 24,
            headerToBodyGap: 16,
            bottomInset: 24,
          ),
        ],
      ),
    ),
    overrides: <Override>[
      libraryQueryIntentProvider.overrideWith(
        () => _FixedQueryIntent(
          LibraryQueryIntent(
            comicKeyword: target == LibraryDisplayTarget.comics ? keyword : '',
            seriesKeyword: target == LibraryDisplayTarget.series ? keyword : '',
            displayTarget: target,
          ),
        ),
      ),
      ...catalogOverrides,
    ],
  );
  await tester.pump();
}

void main() {
  final AppLocalizationsZh l10n = AppLocalizationsZh();

  testWidgets('keyword + pending comics catalog shows loading indicator', (
    WidgetTester tester,
  ) async {
    await _pumpContent(
      tester,
      target: LibraryDisplayTarget.comics,
      keyword: 'zzznomatch',
      catalogOverrides: <Override>[
        libraryComicsCatalogControllerProvider.overrideWith(
          _PendingComicsCatalog.new,
        ),
        librarySeriesCatalogControllerProvider.overrideWith(
          () => _FixedSeriesCatalog(
            const LibrarySeriesCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: '',
              isSeriesTableEmpty: true,
            ),
          ),
        ),
      ],
    );
    await tester.pump();

    expect(find.byType(M3ELoadingIndicator), findsOneWidget);
    expect(find.text(l10n.libraryNoMatchTitle), findsNothing);
    expect(find.text(l10n.libraryEmptyTitle), findsNothing);
  });

  testWidgets(
    'settled empty comics + keyword + non-empty table shows no-match',
    (WidgetTester tester) async {
      await _pumpContent(
        tester,
        target: LibraryDisplayTarget.comics,
        keyword: 'zzznomatch',
        catalogOverrides: <Override>[
          libraryComicsCatalogControllerProvider.overrideWith(
            () => _FixedComicsCatalog(
              LibraryComicsCatalogState(
                items: const <Never>[],
                pagination: _emptyPage,
                filterQuery: 'zzznomatch',
                hasReceivedFirstEmit: true,
                isComicTableEmpty: false,
                suggestions: const <BrowseSearchSuggestion>[
                  BrowseSearchSuggestion(
                    kind: 'replace_query',
                    label: '试试「naruto」',
                    replacementQuery: 'naruto',
                  ),
                ],
              ),
            ),
          ),
          librarySeriesCatalogControllerProvider.overrideWith(
            () => _FixedSeriesCatalog(
              const LibrarySeriesCatalogState(
                items: <Never>[],
                pagination: _emptyPage,
                filterQuery: '',
                isSeriesTableEmpty: true,
              ),
            ),
          ),
        ],
      );

      expect(find.text(l10n.libraryNoMatchTitle), findsOneWidget);
      expect(find.text(l10n.libraryEmptyTitle), findsNothing);
      expect(find.text('试试「naruto」'), findsOneWidget);
      expect(find.byType(M3ELoadingIndicator), findsNothing);
    },
  );

  testWidgets('comics table empty shows library empty title', (
    WidgetTester tester,
  ) async {
    await _pumpContent(
      tester,
      target: LibraryDisplayTarget.comics,
      keyword: '',
      catalogOverrides: <Override>[
        libraryComicsCatalogControllerProvider.overrideWith(
          () => _FixedComicsCatalog(
            const LibraryComicsCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: '',
              hasReceivedFirstEmit: true,
              isComicTableEmpty: true,
            ),
          ),
        ),
        librarySeriesCatalogControllerProvider.overrideWith(
          () => _FixedSeriesCatalog(
            const LibrarySeriesCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: '',
              isSeriesTableEmpty: true,
            ),
          ),
        ),
      ],
    );

    expect(find.text(l10n.libraryEmptyTitle), findsOneWidget);
    expect(find.text(l10n.libraryNoMatchTitle), findsNothing);
  });

  testWidgets('series settled empty + keyword shows no-match', (
    WidgetTester tester,
  ) async {
    await _pumpContent(
      tester,
      target: LibraryDisplayTarget.series,
      keyword: 'zzznomatch',
      catalogOverrides: <Override>[
        libraryComicsCatalogControllerProvider.overrideWith(
          () => _FixedComicsCatalog(
            const LibraryComicsCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: '',
              hasReceivedFirstEmit: true,
              isComicTableEmpty: true,
            ),
          ),
        ),
        librarySeriesCatalogControllerProvider.overrideWith(
          () => _FixedSeriesCatalog(
            const LibrarySeriesCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: 'zzznomatch',
              isSeriesTableEmpty: false,
            ),
          ),
        ),
      ],
    );

    expect(find.text(l10n.libraryNoMatchTitle), findsOneWidget);
    expect(find.text(l10n.librarySeriesEmptyTitle), findsNothing);
  });

  testWidgets('series table empty shows series empty title', (
    WidgetTester tester,
  ) async {
    await _pumpContent(
      tester,
      target: LibraryDisplayTarget.series,
      keyword: '',
      catalogOverrides: <Override>[
        libraryComicsCatalogControllerProvider.overrideWith(
          () => _FixedComicsCatalog(
            const LibraryComicsCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: '',
              hasReceivedFirstEmit: true,
              isComicTableEmpty: true,
            ),
          ),
        ),
        librarySeriesCatalogControllerProvider.overrideWith(
          () => _FixedSeriesCatalog(
            const LibrarySeriesCatalogState(
              items: <Never>[],
              pagination: _emptyPage,
              filterQuery: '',
              isSeriesTableEmpty: true,
            ),
          ),
        ),
      ],
    );

    expect(find.text(l10n.librarySeriesEmptyTitle), findsOneWidget);
  });
}
