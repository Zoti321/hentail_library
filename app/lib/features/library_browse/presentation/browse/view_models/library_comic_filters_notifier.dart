import 'package:eromi/features/comic_metadata/public/contracts.dart'
    show ChipBrowse;
import 'package:eromi/features/comic/public/comic_reading_status.dart';
import 'package:eromi/features/library_browse/domain/browse/library_comic_browse_preferences.dart';
import 'package:eromi/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:eromi/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';

import 'package:eromi/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_metadata_filter_selection.dart';
import 'package:eromi/features/library_browse/domain/browse/library_needs_metadata_only.dart';
import 'package:eromi/features/library_browse/domain/browse/library_tri_state_pick.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:eromi/features/comic/public.dart';
import 'package:eromi/features/library_browse/presentation/browse/models/comic_catalog_query_assembly.dart';

part 'library_comic_filters_notifier.g.dart';

enum LibraryMetadataFacet { tag, author, character, parody }

const ComicCatalogQueryAssembly _comicProjection = ComicCatalogQueryAssembly();

final activeLibraryComicFiltersProvider = Provider(
  (ref) => ref.watch(
    libraryComicFiltersProvider(ref.watch(browseLibraryIdProvider)),
  ),
);

final activeLibraryComicFiltersNotifierProvider = Provider(
  (ref) => ref.watch(
    libraryComicFiltersProvider(ref.watch(browseLibraryIdProvider)).notifier,
  ),
);

/// Comics Tab 的 Library browse preference（筛选 + 排序）唯一事实来源。
///
/// 持有持久化偏好（年龄、媒体类型、标签、作者、仅待补元数据、按系列分组、排序）
/// 与会话级维度（语言 include-set、原作/角色三态）。持久化经注入仓储执行。
/// 派生 [libraryComicFilterQueryProvider] 供 Rust 查询消费。
@Riverpod(keepAlive: true)
class LibraryComicFiltersNotifier extends _$LibraryComicFiltersNotifier {
  LibraryBrowsePreferencesRepository get _preferences =>
      ref.read(libraryBrowsePreferencesRepositoryProvider);
  @override
  FutureOr<LibraryComicBrowsePreferences> build(String? libraryId) =>
      libraryId == null
      ? LibraryComicBrowsePreferences.defaults
      : _preferences.loadComicFilters(libraryId);

  void _apply(LibraryComicBrowsePreferences updated) {
    state = AsyncData<LibraryComicBrowsePreferences>(updated);
  }

  Future<void> toggleReadingStatus(ComicReadingStatus status) async {
    final current = await future;
    _apply(
      current.copyWith(
        readingStatus: status,
        clearReadingStatus: current.readingStatus == status,
      ),
    );
  }

  Future<void> setAgeRestriction(LibraryAgeRestrictionFilter filter) async {
    _apply((await future).copyWith(ageRestriction: filter));
    if (libraryId case final id?) {
      await _preferences.saveComicAgeRestriction(id, filter);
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

  Future<void> toggleMediaType(LibraryMediaTypeFilterOption option) async {
    final LibraryComicBrowsePreferences current = await future;
    final LibraryMediaTypeFilterSelection updated = current.mediaTypeFilter
        .withToggled(option);
    _apply(current.copyWith(mediaTypeFilter: updated));
    if (libraryId case final id?) {
      await _preferences.saveComicMediaTypes(id, updated);
    }
  }

  Future<void> clearMediaType() async {
    _apply(
      (await future).copyWith(
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
      ),
    );
    if (libraryId case final id?) {
      await _preferences.saveComicMediaTypes(
        id,
        const LibraryMediaTypeFilterSelection(),
      );
    }
  }

  Future<void> toggleTag(String name) async {
    await _updateMetadataSelection(
      tags: true,
      transform: (LibraryMetadataFilterSelection current) =>
          current.withToggled(name),
    );
  }

  Future<void> setTagIncludeMode(LibraryMetadataIncludeMode mode) async {
    await _updateMetadataSelection(
      tags: true,
      transform: (LibraryMetadataFilterSelection current) =>
          current.withIncludeMode(mode),
    );
  }

  Future<void> clearTag() async {
    await _updateMetadataSelection(
      tags: true,
      transform: (LibraryMetadataFilterSelection current) => current.cleared(),
    );
  }

  Future<void> toggleAuthor(String name) async {
    await _updateMetadataSelection(
      tags: false,
      transform: (LibraryMetadataFilterSelection current) =>
          current.withToggled(name),
    );
  }

  Future<void> setAuthorIncludeMode(LibraryMetadataIncludeMode mode) async {
    await _updateMetadataSelection(
      tags: false,
      transform: (LibraryMetadataFilterSelection current) =>
          current.withIncludeMode(mode),
    );
  }

  Future<void> clearAuthor() async {
    await _updateMetadataSelection(
      tags: false,
      transform: (LibraryMetadataFilterSelection current) => current.cleared(),
    );
  }

  Future<void> _updateMetadataSelection({
    required bool tags,
    required LibraryMetadataFilterSelection Function(
      LibraryMetadataFilterSelection current,
    )
    transform,
  }) async {
    final LibraryComicBrowsePreferences current = await future;
    final LibraryMetadataFilterSelection updated = transform(
      tags ? current.tagFilter : current.authorFilter,
    );
    _apply(
      tags
          ? current.copyWith(tagFilter: updated)
          : current.copyWith(authorFilter: updated),
    );
    if (tags) {
      if (libraryId case final id?) {
        await _preferences.saveComicTags(id, updated);
      }
    } else {
      if (libraryId case final id?) {
        await _preferences.saveComicAuthors(id, updated);
      }
    }
  }

  Future<void> toggleIncludeSet(LibraryIncludeSetKind kind, String name) async {
    final LibraryComicBrowsePreferences current = await future;
    final Set<String> updated = Set<String>.of(current.includeSetFor(kind));
    if (!updated.add(name)) {
      updated.remove(name);
    }
    _apply(_withIncludeSet(current, kind, updated));
  }

  Future<void> clearIncludeSet(LibraryIncludeSetKind kind) async {
    _apply(_withIncludeSet(await future, kind, const <String>{}));
  }

  LibraryComicBrowsePreferences _withIncludeSet(
    LibraryComicBrowsePreferences current,
    LibraryIncludeSetKind kind,
    Set<String> value,
  ) {
    return switch (kind) {
      LibraryIncludeSetKind.language => current.copyWith(languageFilter: value),
    };
  }

  Future<void> toggleParody(String name) async {
    final LibraryComicBrowsePreferences current = await future;
    _apply(
      current.copyWith(parodyFilter: current.parodyFilter.withToggled(name)),
    );
  }

  Future<void> setParodyIncludeMode(LibraryMetadataIncludeMode mode) async {
    final LibraryComicBrowsePreferences current = await future;
    _apply(
      current.copyWith(
        parodyFilter: current.parodyFilter.withIncludeMode(mode),
      ),
    );
  }

  Future<void> toggleCharacter(String name) async {
    final LibraryComicBrowsePreferences current = await future;
    _apply(
      current.copyWith(
        characterFilter: current.characterFilter.withToggled(name),
      ),
    );
  }

  Future<void> setCharacterIncludeMode(LibraryMetadataIncludeMode mode) async {
    final LibraryComicBrowsePreferences current = await future;
    _apply(
      current.copyWith(
        characterFilter: current.characterFilter.withIncludeMode(mode),
      ),
    );
  }

  Future<void> setNeedsMetadataOnly(bool enabled) async {
    _apply((await future).copyWith(needsMetadataOnly: enabled));
    if (libraryId case final id?) {
      await _preferences.saveNeedsMetadataOnly(id, enabled);
    }
  }

  Future<void> setChips(ChipBrowse chips) async {
    final current = await future;
    final grouping = chips.groupCatalogId == null
        ? current.grouping
        : LibraryComicGrouping.none;
    _apply(current.copyWith(chips: chips, grouping: grouping));
    if (libraryId case final id?) {
      await _preferences.saveComicChips(id, chips);
      if (grouping != current.grouping) {
        await _preferences.saveComicGrouping(id, grouping);
      }
    }
  }

  Future<void> setGrouping(LibraryComicGrouping grouping) async {
    final current = await future;
    if (current.chips.groupCatalogId != null) {
      await setChips(current.chips.groupBy(null));
    }
    _apply((await future).copyWith(grouping: grouping));
    if (libraryId case final id?) {
      await _preferences.saveComicGrouping(id, grouping);
    }
  }

  Future<void> setSortField(LibraryComicSortField field) async {
    final LibraryComicSortOption existing = (await future).sortOption;
    final LibraryComicSortOption next = existing.field == field
        ? existing.copyWith(descending: !existing.descending)
        : LibraryComicSortOption(
            field: field,
            descending: field == LibraryComicSortField.readAt,
          );
    _apply((await future).copyWith(sortOption: next));
    if (libraryId case final id?) {
      await _preferences.saveComicSort(id, next);
    }
  }

  Future<void> removeMetadataPicks(
    LibraryMetadataFacet facet,
    Set<String> names,
  ) async {
    LibraryMetadataFilterSelection remove(
      LibraryMetadataFilterSelection current,
    ) => LibraryMetadataFilterSelection(
      picks: {...current.picks}..removeWhere((key, _) => names.contains(key)),
      includeMode: current.includeMode,
    );
    switch (facet) {
      case LibraryMetadataFacet.tag:
      case LibraryMetadataFacet.author:
        await _updateMetadataSelection(
          tags: facet == LibraryMetadataFacet.tag,
          transform: remove,
        );
      case LibraryMetadataFacet.character:
        final current = await future;
        _apply(
          current.copyWith(characterFilter: remove(current.characterFilter)),
        );
      case LibraryMetadataFacet.parody:
        final current = await future;
        _apply(current.copyWith(parodyFilter: remove(current.parodyFilter)));
    }
  }

  Future<void> clearFilters() => _reset(keepGroupingAndSort: true);

  Future<void> resetAll() => _reset(keepGroupingAndSort: false);

  Future<void> _reset({required bool keepGroupingAndSort}) async {
    final current = await future;
    if (libraryId case final id?) {
      final preferences = _preferences;
      try {
        await preferences.resetComicFilters(
          id,
          keepGroupingAndSort: keepGroupingAndSort,
        );
      } catch (_) {
        // A multi-key reset may have persisted only some of the removals.
        final saved = await preferences.loadComicFilters(id);
        if (ref.mounted && identical(state.value, current)) {
          _apply(
            saved.copyWith(
              readingStatus: current.readingStatus,
              languageFilter: current.languageFilter,
              parodyFilter: current.parodyFilter,
              characterFilter: current.characterFilter,
            ),
          );
        }
        rethrow;
      }
    }
    if (!ref.mounted || !identical(state.value, current)) return;
    final defaults = LibraryComicBrowsePreferences.defaults;
    _apply(
      keepGroupingAndSort
          ? defaults.copyWith(
              chips: ChipBrowse(groupCatalogId: current.chips.groupCatalogId),
              grouping: current.grouping,
              sortOption: current.sortOption,
            )
          : defaults,
    );
  }
}

/// Comics Tab 筛选意图派生出的 Rust 查询 filter（含关键词）。
final Provider<LibraryComicFilter> libraryComicFilterQueryProvider =
    Provider<LibraryComicFilter>((Ref ref) {
      final LibraryComicBrowsePreferences filters =
          ref.watch(activeLibraryComicFiltersProvider).value ??
          LibraryComicBrowsePreferences.defaults;
      final (libraryId, keyword) = ref.watch(
        libraryQueryIntentProvider.select(
          (LibraryQueryIntent intent) =>
              (intent.libraryId, intent.comicKeyword),
        ),
      );
      return _comicProjection.buildListFilter(
        chips: filters.chips,
        ageRestriction: filters.ageRestriction,
        mediaTypeFilter: filters.mediaTypeFilter,
        tagFilter: filters.tagFilter,
        authorFilter: filters.authorFilter,
        languages: filters.languageFilter,
        parodyFilter: filters.parodyFilter,
        characterFilter: filters.characterFilter,
        needsMetadataOnly: filters.needsMetadataOnly,
        readingStatus: filters.readingStatus,
        keyword: keyword,
        libraryId: libraryId,
      );
    });

/// Comics Tab 是否含有非默认筛选 / 排序。
final Provider<bool> libraryComicFiltersIsCustomizedProvider = Provider<bool>((
  Ref ref,
) {
  final LibraryComicBrowsePreferences filters =
      ref.watch(activeLibraryComicFiltersProvider).value ??
      LibraryComicBrowsePreferences.defaults;
  if (filters.chips.isActive ||
      filters.ageRestriction != LibraryAgeRestrictionFilter.unrestricted ||
      filters.mediaTypeFilter.isActive ||
      filters.readingStatus != null ||
      filters.tagFilter.isActive ||
      filters.authorFilter.isActive ||
      filters.languageFilter.isNotEmpty ||
      filters.parodyFilter.isActive ||
      filters.characterFilter.isActive ||
      filters.grouping != LibraryComicGrouping.defaultValue ||
      filters.needsMetadataOnly != LibraryNeedsMetadataOnly.defaultValue) {
    return true;
  }
  return filters.sortOption.field != kLibraryDefaultSortOption.field ||
      filters.sortOption.descending != kLibraryDefaultSortOption.descending;
});
