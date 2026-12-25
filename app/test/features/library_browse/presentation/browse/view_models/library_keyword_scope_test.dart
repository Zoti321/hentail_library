import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:eromi/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_library_browse_shell_preferences_repository.dart';

void main() {
  test(
    'both projections switch immediately and restore only committed searches',
    () async {
      final repository = FakeLibraryBrowseShellPreferencesRepository();
      ProviderContainer session() => ProviderContainer.test(
        overrides: [
          libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
            repository,
          ),
        ],
      );
      final container = session();
      final scope = container.read(browseLibraryIdProvider.notifier);
      final epoch = scope.claim('a');
      await container.read(libraryComicFiltersProvider('a').future);
      await container.read(librarySeriesFiltersProvider('a').future);
      final intent = container.read(libraryQueryIntentProvider.notifier);
      void expectQueries(String id, String? comics, String? series) {
        final comicFilter = container.read(libraryComicFilterQueryProvider);
        final seriesFilter = container.read(librarySeriesFiltersQueryProvider);
        expect((comicFilter.libraryId, comicFilter.query), (id, comics));
        expect((seriesFilter.libraryId, seriesFilter.query), (id, series));
      }

      intent.commitKeyword(' alpha ');
      intent.setDisplayTarget(LibraryDisplayTarget.series);
      intent.commitKeyword('first');
      expectQueries('a', 'alpha', 'first');
      scope.claim('b');
      scope.release(epoch);
      expectQueries('b', null, null);
      await container.read(libraryComicFiltersProvider('b').future);
      await container.read(librarySeriesFiltersProvider('b').future);
      expectQueries('b', null, null);
      intent.commitKeyword('second');
      intent.setDisplayTarget(LibraryDisplayTarget.comics);
      intent.commitKeyword('beta');
      expectQueries('b', 'beta', 'second');
      scope.claim(null);
      expect(container.read(libraryQueryIntentProvider).activeKeyword, isEmpty);
      scope.claim('a');
      expectQueries('a', 'alpha', 'first');
      intent.clearKeyword();
      expectQueries('a', null, 'first');
      scope.claim('b');
      expectQueries('b', 'beta', 'second');
      intent.resetFilter();
      expectQueries('b', null, null);
      scope.claim('a');
      expectQueries('a', null, 'first');
      final restarted = session();
      restarted.read(browseLibraryIdProvider.notifier).claim('a');
      expect(restarted.read(libraryQueryIntentProvider).seriesKeyword, isEmpty);
    },
  );

  test(
    'debounce stays on its tab and cannot survive departure or deletion',
    () {
      fakeAsync((clock) {
        final container = ProviderContainer(
          overrides: [
            libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
              FakeLibraryBrowseShellPreferencesRepository(),
            ),
          ],
        );
        final scope = container.read(browseLibraryIdProvider.notifier);
        scope.claim('a');
        final intent = container.read(libraryQueryIntentProvider.notifier);
        const delay = Duration(milliseconds: 301);
        intent.setFilterQuery('comic');
        intent.setDisplayTarget(LibraryDisplayTarget.series);
        clock.elapse(delay);
        expect(
          container.read(libraryQueryIntentProvider).comicKeyword,
          'comic',
        );
        expect(
          container.read(libraryQueryIntentProvider).seriesKeyword,
          isEmpty,
        );
        intent.setFilterQuery('draft');
        scope.claim('b');
        clock.elapse(delay);
        expect(
          container.read(libraryQueryIntentProvider).seriesKeyword,
          isEmpty,
        );
        scope.claim('a');
        expect(
          container.read(libraryQueryIntentProvider).seriesKeyword,
          isEmpty,
        );
        intent.setFilterQuery('pending');
        intent.forgetLibrary('a');
        clock.elapse(delay);
        expect(
          container.read(libraryQueryIntentProvider).comicKeyword,
          isEmpty,
        );
        expect(
          container.read(libraryQueryIntentProvider).seriesKeyword,
          isEmpty,
        );
        container.dispose();
      });
    },
  );
}
