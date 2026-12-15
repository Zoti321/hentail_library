import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';

import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_catalog_selectors.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/series/public.dart';

part 'library_tab_filter_sort_providers.g.dart';

/// Count restricting dimensions once, regardless of the number of picks.
final libraryFilterCountProvider = Provider.family<int, LibraryDisplayTarget>((
  ref,
  target,
) {
  if (target == LibraryDisplayTarget.series) {
    final prefs =
        ref.watch(activeLibrarySeriesFiltersProvider).value ??
        LibrarySeriesBrowsePreferences.defaults;
    return [
      prefs.ageRestriction != LibraryAgeRestrictionFilter.unrestricted,
      prefs.serializationStatusFilter !=
          LibrarySerializationStatusFilter.unrestricted,
    ].where((active) => active).length;
  }
  final prefs =
      ref.watch(activeLibraryComicFiltersProvider).value ??
      LibraryComicBrowsePreferences.defaults;
  return [
    prefs.ageRestriction != LibraryAgeRestrictionFilter.unrestricted,
    prefs.mediaTypeFilter.isActive,
    prefs.languageFilter.isNotEmpty,
    prefs.needsMetadataOnly,
    prefs.authorFilter.isActive,
    prefs.parodyFilter.isActive,
    prefs.characterFilter.isActive,
    prefs.tagFilter.isActive,
  ].where((active) => active).length;
});

/// 当前 Tab 生效的年龄限制：Comics 取自 [LibraryComicFiltersNotifier]，
/// Series 取自 [LibrarySeriesFiltersNotifier]。
@Riverpod(keepAlive: true)
LibraryAgeRestrictionFilter libraryActiveAgeRestrictionFilter(Ref ref) {
  final LibraryDisplayTarget target = ref.watch(libraryDisplayTargetProvider);
  return switch (target) {
    LibraryDisplayTarget.comics => ref.watch(
      activeLibraryComicFiltersProvider.select(
        (AsyncValue<LibraryComicBrowsePreferences> state) =>
            state.value?.ageRestriction ??
            LibraryAgeRestrictionFilter.unrestricted,
      ),
    ),
    LibraryDisplayTarget.series => ref.watch(
      librarySeriesTabAgeRestrictionFilterProvider,
    ),
  };
}

@Riverpod(keepAlive: true)
LibraryComicSortOption libraryActiveComicSortOption(Ref ref) {
  final LibraryDisplayTarget target = ref.watch(libraryDisplayTargetProvider);
  if (target != LibraryDisplayTarget.comics) {
    return kLibraryDefaultSortOption;
  }
  return ref.watch(
    activeLibraryComicFiltersProvider.select(
      (AsyncValue<LibraryComicBrowsePreferences> state) =>
          state.value?.sortOption ?? kLibraryDefaultSortOption,
    ),
  );
}

@Riverpod(keepAlive: true)
LibrarySeriesSortOption libraryActiveSeriesSortOption(Ref ref) {
  final LibraryDisplayTarget target = ref.watch(libraryDisplayTargetProvider);
  if (target != LibraryDisplayTarget.series) {
    return kLibraryDefaultSeriesSortOption;
  }
  return ref.watch(librarySeriesTabSortOptionProvider);
}

@Riverpod(keepAlive: true)
LibraryAgeRestrictionFilter librarySeriesTabAgeRestrictionFilter(Ref ref) {
  return ref.watch(
    activeLibrarySeriesFiltersProvider.select(
      (AsyncValue<LibrarySeriesBrowsePreferences> state) =>
          state.value?.ageRestriction ??
          LibraryAgeRestrictionFilter.unrestricted,
    ),
  );
}

@Riverpod(keepAlive: true)
LibrarySeriesSortOption librarySeriesTabSortOption(Ref ref) {
  return ref.watch(
    activeLibrarySeriesFiltersProvider.select(
      (AsyncValue<LibrarySeriesBrowsePreferences> state) =>
          state.value?.sortOption ?? kLibraryDefaultSeriesSortOption,
    ),
  );
}

@Riverpod(keepAlive: true)
LibrarySerializationStatusFilter librarySeriesTabSerializationStatusFilter(
  Ref ref,
) {
  return ref.watch(
    activeLibrarySeriesFiltersProvider.select(
      (AsyncValue<LibrarySeriesBrowsePreferences> state) =>
          state.value?.serializationStatusFilter ??
          LibrarySerializationStatusFilter.unrestricted,
    ),
  );
}

@Riverpod(keepAlive: true)
bool librarySeriesTabPreferLibraryRootSeries(Ref ref) {
  return ref.watch(
    libraryBrowseShellPreferencesProvider.select(
      (AsyncValue<LibraryBrowseShellPreferences> async) =>
          async.asData?.value.preferLibraryRootSeries ??
          LibraryBrowseShellPreferences.defaultPreferLibraryRootSeries,
    ),
  );
}

@Riverpod(keepAlive: true)
bool libraryActiveFilterSortIsCustomized(Ref ref) {
  final LibraryDisplayTarget target = ref.watch(libraryDisplayTargetProvider);
  return switch (target) {
    LibraryDisplayTarget.comics => ref.watch(
      libraryComicFiltersIsCustomizedProvider,
    ),
    LibraryDisplayTarget.series => ref.watch(
      librarySeriesFiltersIsCustomizedProvider,
    ),
  };
}
