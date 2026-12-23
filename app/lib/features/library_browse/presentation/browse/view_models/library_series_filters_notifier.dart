import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:hentai_library/features/series/public.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_catalog_query_assembly.dart';

part 'library_series_filters_notifier.g.dart';

final activeLibrarySeriesFiltersProvider = Provider(
  (ref) => ref.watch(
    librarySeriesFiltersProvider(ref.watch(browseLibraryIdProvider)),
  ),
);

final activeLibrarySeriesFiltersNotifierProvider = Provider(
  (ref) => ref.watch(
    librarySeriesFiltersProvider(ref.watch(browseLibraryIdProvider)).notifier,
  ),
);

@Riverpod(keepAlive: true)
class LibrarySeriesFiltersNotifier extends _$LibrarySeriesFiltersNotifier {
  LibraryBrowsePreferencesRepository get _preferences =>
      ref.read(libraryBrowsePreferencesRepositoryProvider);

  @override
  FutureOr<LibrarySeriesBrowsePreferences> build(String? libraryId) =>
      libraryId == null
      ? LibrarySeriesBrowsePreferences.defaults
      : _preferences.loadSeriesFilters(libraryId);

  Future<void> setAgeRestriction(LibraryAgeRestrictionFilter filter) async {
    _apply((await future).copyWith(ageRestriction: filter));
    if (libraryId case final id?) {
      await _preferences.saveSeriesAgeRestriction(id, filter);
    }
  }

  Future<void> toggleAgeRestrictionOption(
    LibraryAgeRestrictionFilter option,
  ) async {
    final LibraryAgeRestrictionFilter existing = (await future).ageRestriction;
    await setAgeRestriction(
      existing == option ? LibraryAgeRestrictionFilter.unrestricted : option,
    );
  }

  Future<void> setSerializationStatusFilter(
    LibrarySerializationStatusFilter filter,
  ) async {
    _apply((await future).copyWith(serializationStatusFilter: filter));
    if (libraryId case final id?) {
      await _preferences.saveSeriesSerializationStatus(id, filter);
    }
  }

  Future<void> toggleSerializationStatusFilterOption(
    LibrarySerializationStatusFilter option,
  ) async {
    final LibrarySerializationStatusFilter existing =
        (await future).serializationStatusFilter;
    await setSerializationStatusFilter(
      existing == option
          ? LibrarySerializationStatusFilter.unrestricted
          : option,
    );
  }

  Future<void> setGrouping(LibrarySeriesGrouping grouping) async {
    _apply((await future).copyWith(grouping: grouping));
    if (libraryId case final id?) {
      await _preferences.saveSeriesGrouping(id, grouping);
    }
  }

  Future<void> setSortField(LibrarySeriesSortField field) async {
    final LibrarySeriesSortOption existing = (await future).sortOption;
    final LibrarySeriesSortOption next = existing.field == field
        ? existing.copyWith(descending: !existing.descending)
        : LibrarySeriesSortOption(field: field);
    _apply((await future).copyWith(sortOption: next));
    if (libraryId case final id?) {
      await _preferences.saveSeriesSort(id, next);
    }
  }

  Future<void> clearFilters() => _reset(keepGroupingAndSort: true);

  Future<void> resetAll() => _reset(keepGroupingAndSort: false);

  Future<void> _reset({required bool keepGroupingAndSort}) async {
    final current = await future;
    if (libraryId case final id?) {
      final preferences = _preferences;
      try {
        await preferences.resetSeriesFilters(
          id,
          keepGroupingAndSort: keepGroupingAndSort,
        );
      } catch (_) {
        // A multi-key reset may have persisted only some of the removals.
        final saved = await preferences.loadSeriesFilters(id);
        if (ref.mounted && identical(state.value, current)) _apply(saved);
        rethrow;
      }
    }
    if (!ref.mounted || !identical(state.value, current)) return;
    final defaults = LibrarySeriesBrowsePreferences.defaults;
    _apply(
      keepGroupingAndSort
          ? defaults.copyWith(
              grouping: current.grouping,
              sortOption: current.sortOption,
            )
          : defaults,
    );
  }

  void _apply(LibrarySeriesBrowsePreferences updated) {
    state = AsyncData<LibrarySeriesBrowsePreferences>(updated);
  }
}

const SeriesCatalogQueryAssembly _seriesProjection =
    SeriesCatalogQueryAssembly();

final Provider<bool> librarySeriesFiltersIsCustomizedProvider = Provider<bool>((
  Ref ref,
) {
  final LibrarySeriesBrowsePreferences filters =
      ref.watch(activeLibrarySeriesFiltersProvider).value ??
      LibrarySeriesBrowsePreferences.defaults;
  return filters != LibrarySeriesBrowsePreferences.defaults;
});

final Provider<LibrarySeriesFilter> librarySeriesFiltersQueryProvider =
    Provider<LibrarySeriesFilter>((Ref ref) {
      final LibrarySeriesBrowsePreferences filters =
          ref.watch(activeLibrarySeriesFiltersProvider).value ??
          LibrarySeriesBrowsePreferences.defaults;
      final String keyword = ref.watch(
        libraryQueryIntentProvider.select(
          (LibraryQueryIntent intent) => intent.seriesKeyword,
        ),
      );
      final bool preferLibraryRootSeries = ref.watch(
        libraryBrowseShellPreferencesProvider.select(
          (AsyncValue<LibraryBrowseShellPreferences> async) =>
              async.asData?.value.preferLibraryRootSeries ??
              LibraryBrowseShellPreferences.defaultPreferLibraryRootSeries,
        ),
      );
      final String? libraryId = ref.watch(browseLibraryIdProvider);
      return _seriesProjection.buildListFilter(
        ageRestriction: filters.ageRestriction,
        serializationStatusFilter: filters.serializationStatusFilter,
        preferLibraryRootSeries: preferLibraryRootSeries,
        keyword: keyword,
        libraryId: libraryId,
      );
    });

final Provider<LibrarySeriesGrouping> librarySeriesTabGroupingProvider =
    Provider<LibrarySeriesGrouping>((Ref ref) {
      return ref.watch(
        activeLibrarySeriesFiltersProvider.select(
          (AsyncValue<LibrarySeriesBrowsePreferences> state) =>
              state.value?.grouping ?? LibrarySeriesGrouping.defaultValue,
        ),
      );
    });
