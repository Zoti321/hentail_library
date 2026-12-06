import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/comic/domain/value_objects/library_comic_filter.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/comic_catalog_query_assembly.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_media_type_filter.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_metadata_filter_selection.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_tri_state_pick.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/comic/public/comic_metadata_types.dart';
import 'package:test/test.dart';

void main() {
  group('ComicCatalogQueryAssembly', () {
    const ComicCatalogQueryAssembly projection = ComicCatalogQueryAssembly();
    const LibraryMetadataFilterSelection emptyMetadataFilter =
        LibraryMetadataFilterSelection();

    test('buildListFilter unrestricted shows all ratings', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
        keyword: '  abc  ',
      );
      expect(filter.showR18, isTrue);
      expect(filter.contentRatings, isNull);
      expect(filter.resourceTypes, isNull);
      expect(filter.query, 'abc');
    });

    test('buildListFilter keeps plus/comma delimiters in query', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
        keyword: '  tagA+tagB,tagC  ',
      );
      expect(filter.query, 'tagA+tagB,tagC');
    });

    test('buildListFilter allAges excludes r18', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.allAges,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
      );
      expect(filter.showR18, isFalse);
      expect(filter.contentRatings, isNull);
    });

    test('buildListFilter r18Only limits to r18 rating', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.r18Only,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
      );
      expect(filter.showR18, isTrue);
      expect(filter.contentRatings, <ContentRating>{ContentRating.r18});
    });

    test('buildListFilter applies active media type filter', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection({
          LibraryMediaTypeFilterOption.pdf,
        }),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
      );
      expect(filter.resourceTypes, <ResourceType>{ResourceType.pdf});
    });

    test('buildListFilter maps tag include-all and author include-any', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: LibraryMetadataFilterSelection(
          picks: <String, LibraryTriStatePick>{
            '百合': LibraryTriStatePick.include,
            '校园': LibraryTriStatePick.include,
          },
          includeMode: LibraryMetadataIncludeMode.all,
        ),
        authorFilter: LibraryMetadataFilterSelection(
          picks: <String, LibraryTriStatePick>{
            '7': LibraryTriStatePick.include,
          },
          includeMode: LibraryMetadataIncludeMode.any,
        ),
      );
      expect(filter.tagsAll, <LibraryTagPick>{
        const LibraryTagPick(name: '百合'),
        const LibraryTagPick(name: '校园'),
      });
      expect(filter.tagsAny, isNull);
      expect(filter.authorsAny, <LibraryAuthorPick>{
        const LibraryAuthorPick(id: 7, name: '7'),
      });
      expect(filter.authorsAll, isNull);
    });

    test('buildListFilter maps exclude picks', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: LibraryMetadataFilterSelection(
          picks: <String, LibraryTriStatePick>{
            'R18': LibraryTriStatePick.exclude,
          },
        ),
        authorFilter: emptyMetadataFilter,
      );
      expect(filter.tagsExclude, <LibraryTagPick>{
        const LibraryTagPick(name: 'R18'),
      });
    });

    test('buildListFilter maps parody and character all/any/exclude', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
        parodyFilter: LibraryMetadataFilterSelection(
          picks: <String, LibraryTriStatePick>{
            'Fate': LibraryTriStatePick.include,
            'Original': LibraryTriStatePick.exclude,
          },
          includeMode: LibraryMetadataIncludeMode.all,
        ),
        characterFilter: LibraryMetadataFilterSelection(
          picks: <String, LibraryTriStatePick>{
            'Saber': LibraryTriStatePick.include,
          },
          includeMode: LibraryMetadataIncludeMode.any,
        ),
      );
      expect(filter.parodiesAll, <String>{'Fate'});
      expect(filter.parodiesExclude, <String>{'Original'});
      expect(filter.charactersAny, <String>{'Saber'});
      expect(filter.charactersAll, isNull);
    });

    test('buildListFilter leaves needs metadata off by default', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection(),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
      );
      expect(filter.needsMetadataOnly, isFalse);
    });

    test('buildListFilter carries needs metadata browse preference', () {
      final LibraryComicFilter filter = projection.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        mediaTypeFilter: const LibraryMediaTypeFilterSelection({
          LibraryMediaTypeFilterOption.pdf,
        }),
        tagFilter: emptyMetadataFilter,
        authorFilter: emptyMetadataFilter,
        needsMetadataOnly: true,
      );
      expect(filter.needsMetadataOnly, isTrue);
      expect(filter.resourceTypes, <ResourceType>{ResourceType.pdf});
    });
  });
}
