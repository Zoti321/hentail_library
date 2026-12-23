import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/repositories/image_set_browse_preferences_repository_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ImageSetBrowsePreferencesRepositoryImpl repository;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'library_sort_comics': 'title',
    });
    repository = const ImageSetBrowsePreferencesRepositoryImpl();
  });

  test('load returns defaults when empty', () async {
    expect(await repository.load('new'), ImageSetBrowsePreferences.defaults);
  });

  test('save and reset affect only the requested Image set library', () async {
    final ImageSetBrowsePreferences saved = ImageSetBrowsePreferences(
      authors: const ImageSetFacetFilter(any: <String>{'A'}),
      tags: const ImageSetFacetFilter(unassigned: true),
      requireImages: true,
      sort: const ImageSetSortOption(
        field: ImageSetSortField.imageCount,
        descending: true,
      ),
      grouping: ImageSetGrouping.byAuthor,
      pageSize: 100,
    );
    await repository.save('a', saved);
    expect(await repository.load('b'), ImageSetBrowsePreferences.defaults);
    const other = ImageSetBrowsePreferences(requireImages: false);
    await repository.save('b', other);

    expect(await repository.load('a'), saved);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('library_sort_comics'), 'title');
    expect(prefs.containsKey(kImageSetBrowsePageSizeKey), isFalse);

    await repository.reset('a');
    expect(await repository.load('a'), ImageSetBrowsePreferences.defaults);
    expect(await repository.load('b'), other);
    await repository.reset('b');
    expect(prefs.getKeys(), <String>{'library_sort_comics'});
  });

  test('normalizes invalid page size to default option', () async {
    await repository.save('a', const ImageSetBrowsePreferences(pageSize: 7));
    expect((await repository.load('a')).pageSize, 50);
  });

  test(
    'returning and resetting during a save sees complete preferences',
    () async {
      const saved = ImageSetBrowsePreferences(
        characters: ImageSetFacetFilter(any: {'Character'}),
        pageSize: 100,
      );
      await repository.load('a');
      final saving = repository.save('a', saved);
      final returning = repository.load('a');
      final resetting = repository.reset('a');
      await Future.wait([saving, resetting]);
      expect(await returning, saved);
      expect(await repository.load('a'), ImageSetBrowsePreferences.defaults);
    },
  );

  test(
    'migration seeds all existing galleries once and retires shared keys',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'image_set_browse_page_size': 100,
        'image_set_browse_authors_any': <String>['Author'],
        'image_set_browse_tags_unassigned': true,
        'image_set_browse_parodies_any': <String>['Parody'],
        'image_set_browse_characters_any': <String>['Character'],
        'image_set_browse_require_images': false,
        'image_set_browse_grouping': 'byAuthor',
        'image_set_browse_sort_field': 'createdAt',
        'image_set_browse_sort_descending': true,
        'image_set_browse_carrier_shape': 'obsolete',
      });
      const legacy = ImageSetBrowsePreferences(
        authors: ImageSetFacetFilter(any: <String>{'Author'}),
        tags: ImageSetFacetFilter(unassigned: true),
        parodies: ImageSetFacetFilter(any: <String>{'Parody'}),
        characters: ImageSetFacetFilter(any: <String>{'Character'}),
        requireImages: false,
        grouping: ImageSetGrouping.byAuthor,
        sort: ImageSetSortOption(
          field: ImageSetSortField.createdAt,
          descending: true,
        ),
        pageSize: 100,
      );
      await repository.migrateLegacy(['a', 'b']);
      expect(await repository.load('a'), legacy);
      await repository.reset('a');
      await repository.migrateLegacy(['a', 'b', 'new']);
      expect(await repository.load('a'), ImageSetBrowsePreferences.defaults);
      expect(await repository.load('b'), legacy);
      expect(await repository.load('new'), ImageSetBrowsePreferences.defaults);

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().intersection(kImageSetBrowsePreferenceKeys.toSet()),
        isEmpty,
      );
      expect(prefs.containsKey('image_set_browse_carrier_shape'), isFalse);
      await prefs.setInt('image_set_browse_page_size', 100);
      await repository.migrateLegacy(['a', 'b', 'new']);
      expect(await repository.load('a'), ImageSetBrowsePreferences.defaults);
      expect(await repository.load('new'), ImageSetBrowsePreferences.defaults);
    },
  );
}
