import 'package:eromi/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:eromi/features/comic/public/comic_reading_status.dart';
import 'package:eromi/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:eromi/features/library_browse/domain/browse/library_comic_browse_preferences.dart';

import 'package:eromi/features/comic/public/comic_metadata_types.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:eromi/features/comic/domain/value_objects/library_comic_filter.dart';
import 'package:eromi/features/comic/domain/value_objects/library_comic_sort_option.dart';
import 'package:eromi/features/comic/domain/value_objects/library_comic_grouping.dart';
import 'package:eromi/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:eromi/features/library_browse/domain/browse/library_needs_metadata_only.dart';
import 'package:eromi/features/library_browse/domain/browse/library_tri_state_pick.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:eromi/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../support/fakes/author_repository_test_fakes.dart';

ProviderContainer _createContainer() {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      ...libraryBrowsePreferencesOverrides(),
      authorRepoProvider.overrideWithValue(const EmptyAuthorRepository()),
    ],
  );
  addTearDown(container.dispose);
  container.read(browseLibraryIdProvider.notifier).setId('a');
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'personal reading filter is scoped, projected and cleared explicitly',
    () async {
      final container = _createContainer();
      await container.read(libraryComicFiltersProvider('a').future);
      final notifier = container.read(
        activeLibraryComicFiltersNotifierProvider,
      );
      await notifier.toggleReadingStatus(ComicReadingStatus.onHold);
      expect(
        container.read(libraryComicFilterQueryProvider).readingStatus,
        ComicReadingStatus.onHold,
      );
      expect(container.read(libraryComicFiltersIsCustomizedProvider), isTrue);
      await container.read(libraryComicFiltersProvider('b').future);
      expect(
        container.read(libraryComicFiltersProvider('b')).value?.readingStatus,
        isNull,
      );
      await notifier.toggleReadingStatus(ComicReadingStatus.onHold);
      expect(
        container.read(libraryComicFilterQueryProvider).readingStatus,
        isNull,
      );
      await notifier.toggleReadingStatus(ComicReadingStatus.read);
      await notifier.clearFilters();
      expect(
        container.read(libraryComicFilterQueryProvider).readingStatus,
        isNull,
      );
    },
  );

  test(
    'selecting readAt for the first time defaults to descending, then toggles',
    () async {
      final ProviderContainer container = _createContainer();
      await container.read(libraryComicFiltersProvider('a').future);

      await container
          .read(activeLibraryComicFiltersNotifierProvider)
          .setSortField(LibraryComicSortField.readAt);

      LibraryComicSortOption sort = (await container.read(
        libraryComicFiltersProvider('a').future,
      )).sortOption;
      expect(sort.field, LibraryComicSortField.readAt);
      expect(sort.descending, isTrue);

      await container
          .read(activeLibraryComicFiltersNotifierProvider)
          .setSortField(LibraryComicSortField.readAt);

      sort = (await container.read(libraryComicFiltersProvider('a').future))
          .sortOption;
      expect(sort.field, LibraryComicSortField.readAt);
      expect(sort.descending, isFalse);
    },
  );

  test('selecting a non-readAt field for the first time still defaults to ascending', () async {
    final ProviderContainer container = _createContainer();
    await container.read(libraryComicFiltersProvider('a').future);

    await container
        .read(activeLibraryComicFiltersNotifierProvider)
        .setSortField(LibraryComicSortField.createdAt);

    final LibraryComicSortOption sort = (await container.read(
      libraryComicFiltersProvider('a').future,
    )).sortOption;
    expect(sort.field, LibraryComicSortField.createdAt);
    expect(sort.descending, isFalse);
  });

  test('resetAll restores every comics filter and sort to defaults', () async {
    final ProviderContainer container = _createContainer();
    await container.read(libraryComicFiltersProvider('a').future);
    final LibraryComicFiltersNotifier notifier = container.read(
      activeLibraryComicFiltersNotifierProvider,
    );

    await notifier.setAgeRestriction(LibraryAgeRestrictionFilter.r18Only);
    await notifier.toggleMediaType(LibraryMediaTypeFilterOption.pdf);
    await notifier.toggleTag('glasses');
    await notifier.toggleAuthor('1');
    await notifier.toggleIncludeSet(LibraryIncludeSetKind.language, 'zh');
    await notifier.toggleParody('p');
    await notifier.toggleCharacter('c');
    await notifier.setNeedsMetadataOnly(true);
    await notifier.setGrouping(LibraryComicGrouping.none);
    await notifier.setSortField(LibraryComicSortField.createdAt);

    await notifier.resetAll();

    final LibraryComicBrowsePreferences state = await container.read(
      libraryComicFiltersProvider('a').future,
    );
    expect(state.ageRestriction, LibraryAgeRestrictionFilter.unrestricted);
    expect(state.mediaTypeFilter.isActive, isFalse);
    expect(state.tagFilter.isActive, isFalse);
    expect(state.authorFilter.isActive, isFalse);
    expect(state.languageFilter, isEmpty);
    expect(state.parodyFilter.isActive, isFalse);
    expect(state.characterFilter.isActive, isFalse);
    expect(state.needsMetadataOnly, LibraryNeedsMetadataOnly.defaultValue);
    expect(state.grouping, LibraryComicGrouping.defaultValue);
    expect(state.sortOption.field, kLibraryDefaultSortOption.field);
    expect(state.sortOption.descending, kLibraryDefaultSortOption.descending);
  });

  test('preferences persist across containers', () async {
    final ProviderContainer first = _createContainer();
    await first.read(libraryComicFiltersProvider('a').future);
    final LibraryComicFiltersNotifier notifier = first.read(
      activeLibraryComicFiltersNotifierProvider,
    );
    await notifier.setAgeRestriction(LibraryAgeRestrictionFilter.allAges);
    await notifier.toggleMediaType(LibraryMediaTypeFilterOption.epub);
    await notifier.setNeedsMetadataOnly(true);
    await notifier.setGrouping(LibraryComicGrouping.none);
    await notifier.setSortField(LibraryComicSortField.fileSize);
    first.dispose();

    final ProviderContainer second = _createContainer();
    final LibraryComicBrowsePreferences state = await second.read(
      libraryComicFiltersProvider('a').future,
    );
    expect(state.ageRestriction, LibraryAgeRestrictionFilter.allAges);
    expect(state.mediaTypeFilter.selected, <LibraryMediaTypeFilterOption>{
      LibraryMediaTypeFilterOption.epub,
    });
    expect(state.needsMetadataOnly, isTrue);
    expect(state.grouping, LibraryComicGrouping.none);
    expect(state.sortOption.field, LibraryComicSortField.fileSize);
  });

  test('session include-sets do not persist across containers', () async {
    final ProviderContainer first = _createContainer();
    await first.read(libraryComicFiltersProvider('a').future);
    await first
        .read(activeLibraryComicFiltersNotifierProvider)
        .toggleIncludeSet(LibraryIncludeSetKind.language, 'zh');
    first.dispose();

    final ProviderContainer second = _createContainer();
    final LibraryComicBrowsePreferences state = await second.read(
      libraryComicFiltersProvider('a').future,
    );
    expect(state.languageFilter, isEmpty);
  });

  test('derived query filter and isCustomized reflect current state', () async {
    final ProviderContainer container = _createContainer();
    await container.read(libraryComicFiltersProvider('a').future);
    expect(container.read(libraryComicFiltersIsCustomizedProvider), isFalse);

    await container
        .read(activeLibraryComicFiltersNotifierProvider)
        .setAgeRestriction(LibraryAgeRestrictionFilter.r18Only);

    expect(container.read(libraryComicFiltersIsCustomizedProvider), isTrue);
    final LibraryComicFilter filter = container.read(
      libraryComicFilterQueryProvider,
    );
    expect(filter.showR18, isTrue);
    expect(filter.contentRatings, <ContentRating>{ContentRating.r18});
  });

  test(
    'tag and author tri-state toggles survive to the query filter',
    () async {
      final ProviderContainer container = _createContainer();
      await container.read(libraryComicFiltersProvider('a').future);
      final LibraryComicFiltersNotifier notifier = container.read(
        activeLibraryComicFiltersNotifierProvider,
      );
      await notifier.toggleTag('glasses');
      await notifier.setTagIncludeMode(LibraryMetadataIncludeMode.all);
      await notifier.toggleAuthor('42');

      final LibraryComicBrowsePreferences state = await container.read(
        libraryComicFiltersProvider('a').future,
      );
      expect(
        state.tagFilter.pickStateFor('glasses'),
        LibraryTriStatePick.include,
      );
      expect(state.tagFilter.includeMode, LibraryMetadataIncludeMode.all);
      expect(state.authorFilter.includeNames(), <String>{'42'});
    },
  );

  test('parody and character tri-state stay session-scoped', () async {
    final ProviderContainer first = _createContainer();
    await first.read(libraryComicFiltersProvider('a').future);
    final LibraryComicFiltersNotifier notifier = first.read(
      activeLibraryComicFiltersNotifierProvider,
    );
    await notifier.toggleParody('Fate');
    await notifier.setParodyIncludeMode(LibraryMetadataIncludeMode.all);
    await notifier.toggleCharacter('Saber');
    await notifier.toggleCharacter('Saber');

    LibraryComicBrowsePreferences state = await first.read(
      libraryComicFiltersProvider('a').future,
    );
    expect(
      state.parodyFilter.pickStateFor('Fate'),
      LibraryTriStatePick.include,
    );
    expect(state.parodyFilter.includeMode, LibraryMetadataIncludeMode.all);
    expect(
      state.characterFilter.pickStateFor('Saber'),
      LibraryTriStatePick.exclude,
    );

    final LibraryComicFilter filter = first.read(
      libraryComicFilterQueryProvider,
    );
    expect(filter.parodiesAll, <String>{'Fate'});
    expect(filter.charactersExclude, <String>{'Saber'});
    first.dispose();

    final ProviderContainer second = _createContainer();
    state = await second.read(libraryComicFiltersProvider('a').future);
    expect(state.parodyFilter.isActive, isFalse);
    expect(state.characterFilter.isActive, isFalse);
  });
}
