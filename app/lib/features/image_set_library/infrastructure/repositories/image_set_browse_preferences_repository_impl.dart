import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:eromi/features/image_set_library/domain/image_set_browse_preferences_repository.dart';
import 'package:eromi/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:eromi/infrastructure/preferences/library_scoped_preferences.dart';
import 'package:eromi/shared/domain/models/value_objects/library_tab_page_size_settings.dart';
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

const _chipsKey = 'image_set_chip_filters_v1';
const List<String> kImageSetBrowsePreferenceKeys = <String>[
  _chipsKey,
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
  const ImageSetBrowsePreferencesRepositoryImpl({this.loadChipIndex});
  final Future<ChipBrowseIndex> Function()? loadChipIndex;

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
    final loaded = ImageSetBrowsePreferences(
      chips: ChipBrowse.decode(prefs.getString(_chipsKey)),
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
    final loadIndex = loadChipIndex;
    if (loadIndex == null ||
        (!loaded.chips.isActive &&
            !loaded.tags.isActive &&
            !loaded.parodies.isActive &&
            !loaded.characters.isActive)) {
      return loaded;
    }
    final index = await loadIndex();
    final chips = index.restore(
      loaded.chips,
      legacy: [
        for (final (semantic, facet) in [
          ('Tag', loaded.tags),
          ('Parody', loaded.parodies),
          ('Character', loaded.characters),
        ]) ...[
          (semantic, ChipMode.any, facet.any),
          if (facet.unassigned) (semantic, ChipMode.unassigned, <String>{}),
        ],
      ],
    );
    final next = loaded.copyWith(
      chips: chips,
      tags: const ImageSetFacetFilter(),
      parodies: const ImageSetFacetFilter(),
      characters: const ImageSetFacetFilter(),
    );
    if (next != loaded) await save(libraryId, next);
    return next;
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
      if (normalized.chips.isActive)
        prefs.setString(_chipsKey, normalized.chips.encode())
      else
        prefs.remove(_chipsKey),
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
