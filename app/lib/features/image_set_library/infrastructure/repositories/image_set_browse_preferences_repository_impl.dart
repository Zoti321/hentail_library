import 'package:hentai_library/features/image_set_library/domain/image_set_browse_preferences_repository.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:hentai_library/infrastructure/preferences/library_scoped_preferences.dart';
import 'package:hentai_library/shared/domain/models/value_objects/library_tab_page_size_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences keys for Image set browse — must not collide with Comic/Series.
const String kImageSetBrowsePageSizeKey = 'image_set_browse_page_size';
const String kImageSetBrowseSortFieldKey = 'image_set_browse_sort_field';
const String kImageSetBrowseSortDescKey = 'image_set_browse_sort_descending';
const String kImageSetBrowseGroupingKey = 'image_set_browse_grouping';
const String kImageSetBrowseRequireImagesKey =
    'image_set_browse_require_images';

/// Legacy ADR-0068 key; discarded during migration.
const String kImageSetBrowseCarrierShapeKey = 'image_set_browse_carrier_shape';
const String kImageSetBrowseAuthorsAnyKey = 'image_set_browse_authors_any';
const String kImageSetBrowseAuthorsUnassignedKey =
    'image_set_browse_authors_unassigned';
const String kImageSetBrowseTagsAnyKey = 'image_set_browse_tags_any';
const String kImageSetBrowseTagsUnassignedKey =
    'image_set_browse_tags_unassigned';
const String kImageSetBrowseParodiesAnyKey = 'image_set_browse_parodies_any';
const String kImageSetBrowseParodiesUnassignedKey =
    'image_set_browse_parodies_unassigned';
const String kImageSetBrowseCharactersAnyKey =
    'image_set_browse_characters_any';
const String kImageSetBrowseCharactersUnassignedKey =
    'image_set_browse_characters_unassigned';

const List<String> kImageSetBrowsePreferenceKeys = <String>[
  kImageSetBrowsePageSizeKey,
  kImageSetBrowseSortFieldKey,
  kImageSetBrowseSortDescKey,
  kImageSetBrowseGroupingKey,
  kImageSetBrowseRequireImagesKey,
  kImageSetBrowseAuthorsAnyKey,
  kImageSetBrowseAuthorsUnassignedKey,
  kImageSetBrowseTagsAnyKey,
  kImageSetBrowseTagsUnassignedKey,
  kImageSetBrowseParodiesAnyKey,
  kImageSetBrowseParodiesUnassignedKey,
  kImageSetBrowseCharactersAnyKey,
  kImageSetBrowseCharactersUnassignedKey,
];

class ImageSetBrowsePreferencesRepositoryImpl
    implements ImageSetBrowsePreferencesRepository {
  const ImageSetBrowsePreferencesRepositoryImpl();

  @override
  Future<void> migrateLegacy(Iterable<String> libraryIds) async {
    final prefs = await SharedPreferences.getInstance();
    await LibraryScopedPreferences.migrate(
      prefs,
      libraryIds,
      kImageSetBrowsePreferenceKeys,
      completionKey: 'image_set_browse_scoped_v1',
      prepare: () async {
        if (prefs.containsKey(kImageSetBrowseCarrierShapeKey)) {
          await checkPreferenceWrite(
            kImageSetBrowseCarrierShapeKey,
            prefs.remove(kImageSetBrowseCarrierShapeKey),
          );
        }
      },
    );
  }

  @override
  Future<ImageSetBrowsePreferences> load(String libraryId) async {
    final prefs = LibraryScopedPreferences(
      await SharedPreferences.getInstance(),
      libraryId,
    );
    return ImageSetBrowsePreferences(
      authors: _readFacet(
        prefs,
        anyKey: kImageSetBrowseAuthorsAnyKey,
        unassignedKey: kImageSetBrowseAuthorsUnassignedKey,
      ),
      tags: _readFacet(
        prefs,
        anyKey: kImageSetBrowseTagsAnyKey,
        unassignedKey: kImageSetBrowseTagsUnassignedKey,
      ),
      parodies: _readFacet(
        prefs,
        anyKey: kImageSetBrowseParodiesAnyKey,
        unassignedKey: kImageSetBrowseParodiesUnassignedKey,
      ),
      characters: _readFacet(
        prefs,
        anyKey: kImageSetBrowseCharactersAnyKey,
        unassignedKey: kImageSetBrowseCharactersUnassignedKey,
      ),
      requireImages: prefs.getBool(kImageSetBrowseRequireImagesKey) ?? true,
      sort: ImageSetSortOption(
        field: _readSortField(prefs.getString(kImageSetBrowseSortFieldKey)),
        descending: prefs.getBool(kImageSetBrowseSortDescKey) ?? false,
      ),
      grouping: _readGrouping(prefs.getString(kImageSetBrowseGroupingKey)),
      pageSize: normalizeLibraryPageSize(
        prefs.getInt(kImageSetBrowsePageSizeKey),
      ),
    );
  }

  @override
  Future<void> save(
    String libraryId,
    ImageSetBrowsePreferences preferences,
  ) async {
    final prefs = LibraryScopedPreferences(
      await SharedPreferences.getInstance(),
      libraryId,
    );
    final ImageSetBrowsePreferences normalized = preferences.copyWith(
      pageSize: normalizeLibraryPageSize(preferences.pageSize),
    );
    // Update the entire cached query before yielding to another load or reset.
    await Future.wait([
      prefs.setInt(kImageSetBrowsePageSizeKey, normalized.pageSize),
      prefs.setString(
        kImageSetBrowseSortFieldKey,
        _sortFieldKey(normalized.sort.field),
      ),
      prefs.setBool(kImageSetBrowseSortDescKey, normalized.sort.descending),
      prefs.setString(
        kImageSetBrowseGroupingKey,
        _groupingKey(normalized.grouping),
      ),
      prefs.setBool(kImageSetBrowseRequireImagesKey, normalized.requireImages),
      ..._writeFacet(
        prefs,
        normalized.authors,
        anyKey: kImageSetBrowseAuthorsAnyKey,
        unassignedKey: kImageSetBrowseAuthorsUnassignedKey,
      ),
      ..._writeFacet(
        prefs,
        normalized.tags,
        anyKey: kImageSetBrowseTagsAnyKey,
        unassignedKey: kImageSetBrowseTagsUnassignedKey,
      ),
      ..._writeFacet(
        prefs,
        normalized.parodies,
        anyKey: kImageSetBrowseParodiesAnyKey,
        unassignedKey: kImageSetBrowseParodiesUnassignedKey,
      ),
      ..._writeFacet(
        prefs,
        normalized.characters,
        anyKey: kImageSetBrowseCharactersAnyKey,
        unassignedKey: kImageSetBrowseCharactersUnassignedKey,
      ),
    ]);
  }

  @override
  Future<void> reset(String libraryId) async {
    final prefs = LibraryScopedPreferences(
      await SharedPreferences.getInstance(),
      libraryId,
    );
    await Future.wait(kImageSetBrowsePreferenceKeys.map(prefs.remove));
  }
}

ImageSetFacetFilter _readFacet(
  LibraryScopedPreferences prefs, {
  required String anyKey,
  required String unassignedKey,
}) {
  final List<String> any = prefs.getStringList(anyKey) ?? const <String>[];
  return ImageSetFacetFilter(
    any: any.toSet(),
    unassigned: prefs.getBool(unassignedKey) ?? false,
  );
}

List<Future<void>> _writeFacet(
  LibraryScopedPreferences prefs,
  ImageSetFacetFilter filter, {
  required String anyKey,
  required String unassignedKey,
}) {
  if (!filter.isActive) {
    return [prefs.remove(anyKey), prefs.remove(unassignedKey)];
  }
  final List<String> sorted = filter.any.toList()..sort();
  return [
    prefs.setStringList(anyKey, sorted),
    prefs.setBool(unassignedKey, filter.unassigned),
  ];
}

ImageSetSortField _readSortField(String? raw) => switch (raw) {
  'imageCount' => ImageSetSortField.imageCount,
  'createdAt' => ImageSetSortField.createdAt,
  'relativePath' => ImageSetSortField.relativePath,
  _ => ImageSetSortField.name,
};

String _sortFieldKey(ImageSetSortField field) => switch (field) {
  ImageSetSortField.name => 'name',
  ImageSetSortField.imageCount => 'imageCount',
  ImageSetSortField.createdAt => 'createdAt',
  ImageSetSortField.relativePath => 'relativePath',
};

ImageSetGrouping _readGrouping(String? raw) => switch (raw) {
  'byAuthor' => ImageSetGrouping.byAuthor,
  _ => ImageSetGrouping.none,
};

String _groupingKey(ImageSetGrouping grouping) => switch (grouping) {
  ImageSetGrouping.none => 'none',
  ImageSetGrouping.byAuthor => 'byAuthor',
};
