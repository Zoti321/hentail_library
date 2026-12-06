import 'package:hentai_library/features/library_browse/domain/browse/normalize_browse_keyword.dart';
import 'package:test/test.dart';

void main() {
  test('normalizeBrowseKeyword trims and maps blank to empty', () {
    expect(normalizeBrowseKeyword(null), '');
    expect(normalizeBrowseKeyword(''), '');
    expect(normalizeBrowseKeyword('   '), '');
    expect(normalizeBrowseKeyword('  abc  '), 'abc');
    expect(normalizeBrowseKeyword('a b'), 'a b');
  });
}
