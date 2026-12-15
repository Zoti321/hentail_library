import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/comic/public/l10n/comic_l10n.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_metadata_filter_selection.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_series_browse_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_filter_metadata_names_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/l10n/library_browse_l10n.dart';
import 'package:hentai_library/features/series/public.dart';
import 'package:hentai_library/features/series/public/l10n/series_l10n.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';

/// Display projection shared by the search summary and filter panel.
class LibraryFilterDetails {
  LibraryFilterDetails(
    AppLocalizations l10n,
    WidgetRef ref,
    LibraryDisplayTarget target, {
    bool panel = false,
  }) {
    void add(String group, String value, VoidCallback remove) {
      summaries[group] = value;
      if (panel) picks.add((label: '$group · $value', remove: remove));
    }

    String sortLabel(String field, bool descending) => [
      field,
      descending ? l10n.librarySortDescending : l10n.librarySortAscending,
    ].join(' · ');
    if (target == LibraryDisplayTarget.series) {
      final prefs =
          ref.watch(activeLibrarySeriesFiltersProvider).value ??
          LibrarySeriesBrowsePreferences.defaults;
      final notifier = ref.watch(activeLibrarySeriesFiltersNotifierProvider);
      if (prefs.ageRestriction != LibraryAgeRestrictionFilter.unrestricted) {
        add(
          l10n.libraryAgeRestrictionFilter,
          l10n.libraryAgeRestrictionFilterLabel(prefs.ageRestriction),
          () => notifier.setAgeRestriction(
            LibraryAgeRestrictionFilter.unrestricted,
          ),
        );
      }
      if (prefs.serializationStatusFilter !=
          LibrarySerializationStatusFilter.unrestricted) {
        add(
          l10n.librarySerializationStatusFilter,
          l10n.librarySerializationStatusFilterLabel(
            prefs.serializationStatusFilter,
          ),
          () => notifier.setSerializationStatusFilter(
            LibrarySerializationStatusFilter.unrestricted,
          ),
        );
      }
      if (panel || prefs.grouping != LibrarySeriesGrouping.defaultValue) {
        summaries[l10n.libraryGroupSection] =
            prefs.grouping == LibrarySeriesGrouping.none
            ? l10n.libraryGroupNone
            : l10n.libraryGroupBySerializationStatus;
      }
      if (panel || prefs.sortOption != kLibraryDefaultSeriesSortOption) {
        summaries[l10n.librarySortSection] = sortLabel(
          l10n.librarySeriesSortFieldLabel(prefs.sortOption.field),
          prefs.sortOption.descending,
        );
      }
      return;
    }
    final prefs =
        ref.watch(activeLibraryComicFiltersProvider).value ??
        LibraryComicBrowsePreferences.defaults;
    final notifier = ref.watch(activeLibraryComicFiltersNotifierProvider);
    if (prefs.ageRestriction != LibraryAgeRestrictionFilter.unrestricted) {
      add(
        l10n.libraryAgeRestrictionFilter,
        l10n.libraryAgeRestrictionFilterLabel(prefs.ageRestriction),
        () => notifier.setAgeRestriction(
          LibraryAgeRestrictionFilter.unrestricted,
        ),
      );
    }
    if (prefs.mediaTypeFilter.isActive) {
      for (final option in prefs.mediaTypeFilter.selected) {
        add(
          l10n.libraryMediaTypeFilter,
          l10n.libraryMediaTypeFilterLabel(option),
          () => notifier.toggleMediaType(option),
        );
      }
      summaries[l10n.libraryMediaTypeFilter] = prefs.mediaTypeFilter.selected
          .map(l10n.libraryMediaTypeFilterLabel)
          .join(', ');
    }
    if (prefs.languageFilter.isNotEmpty) {
      for (final name in prefs.languageFilter) {
        add(
          l10n.libraryLanguageFilter,
          l10n.comicLanguageLabel(name),
          () => notifier.toggleIncludeSet(LibraryIncludeSetKind.language, name),
        );
      }
      summaries[l10n.libraryLanguageFilter] = prefs.languageFilter
          .map(l10n.comicLanguageLabel)
          .join(', ');
    }
    if (prefs.needsMetadataOnly) {
      add(
        l10n.libraryOrganizeFilter,
        l10n.libraryNeedsMetadataOnlyFilter,
        () => notifier.setNeedsMetadataOnly(false),
      );
    }
    void metadata(
      LibraryMetadataFacet facet,
      String group,
      LibraryMetadataFilterSelection selection,
    ) {
      if (!selection.isActive) return;
      final included = selection.includeNames();
      final excluded = selection.excludeNames();
      final summary = [
        if (included.isNotEmpty)
          l10n.libraryIncludeSelection('${included.length}'),
        if (excluded.isNotEmpty)
          l10n.libraryExcludeSelection('${excluded.length}'),
      ].join(' · ');
      summaries[group] = summary;
      if (!panel) return;
      final labels = facet == LibraryMetadataFacet.author
          ? ref.watch(libraryFilterAuthorLabelsProvider)
          : null;
      void addPicks(Set<String> keys, String Function(String) describe) {
        final missing = <String>{};
        for (final key in keys) {
          final name = labels == null ? key : labels[key];
          if (name == null) {
            missing.add(key);
            continue;
          }
          picks.add((
            label: '$group · ${describe(name)}',
            remove: () => notifier.removeMetadataPicks(facet, {key}),
          ));
        }
        if (missing.isNotEmpty) {
          picks.add((
            label: '$group · ${describe(missing.length.toString())}',
            remove: () => notifier.removeMetadataPicks(facet, missing),
          ));
        }
      }

      addPicks(included, l10n.libraryIncludeSelection);
      addPicks(excluded, l10n.libraryExcludeSelection);
    }

    metadata(
      LibraryMetadataFacet.author,
      l10n.libraryAuthorFilter,
      prefs.authorFilter,
    );
    metadata(
      LibraryMetadataFacet.parody,
      l10n.libraryParodyFilter,
      prefs.parodyFilter,
    );
    metadata(
      LibraryMetadataFacet.character,
      l10n.libraryCharacterFilter,
      prefs.characterFilter,
    );
    metadata(LibraryMetadataFacet.tag, l10n.libraryTagFilter, prefs.tagFilter);
    if (panel || prefs.grouping != LibraryComicGrouping.defaultValue) {
      summaries[l10n.libraryGroupSection] =
          prefs.grouping == LibraryComicGrouping.none
          ? l10n.libraryGroupNone
          : l10n.libraryGroupBySeries;
    }
    if (panel || prefs.sortOption != kLibraryDefaultSortOption) {
      summaries[l10n.librarySortSection] = sortLabel(
        l10n.libraryComicSortFieldLabel(prefs.sortOption.field),
        prefs.sortOption.descending,
      );
    }
  }

  final summaries = <String, String>{};
  final picks = <({String label, VoidCallback remove})>[];
}
