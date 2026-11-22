import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/models/series_catalog_query_assembly.dart';
import 'package:hentai_library/features/series/domain/library_series_filter.dart';
import 'package:test/test.dart';

void main() {
  group('SeriesCatalogQueryAssembly', () {
    const SeriesCatalogQueryAssembly assembly = SeriesCatalogQueryAssembly();

    test('buildListFilter trims keyword into query', () {
      final LibrarySeriesFilter filter = assembly.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        keyword: '  series  ',
      );
      expect(filter.query, 'series');
    });

    test('buildListFilter maps blank keyword to null query', () {
      final LibrarySeriesFilter filter = assembly.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        keyword: '   ',
      );
      expect(filter.query, isNull);
    });

    test('buildListFilter keeps plus/comma delimiters in query', () {
      final LibrarySeriesFilter filter = assembly.buildListFilter(
        ageRestriction: LibraryAgeRestrictionFilter.unrestricted,
        keyword: '  a+b,c  ',
      );
      expect(filter.query, 'a+b,c');
    });
  });
}
