import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/infrastructure/mappers/comic_collection_frb_mapper.dart';
import 'package:hentai_library/src/rust/api/comic_collection.dart';
import 'package:test/test.dart';

void main() {
  test('comicUserCollectionFromFrb maps fields', () {
    const ComicCollectionFrbDto dto = ComicCollectionFrbDto(
      collectionId: 'c1',
      libraryId: 'lib',
      name: 'Favorites',
      memberComicIds: <String>['a', 'b'],
    );
    final ComicUserCollection model = comicUserCollectionFromFrb(dto);
    expect(model.collectionId, 'c1');
    expect(model.libraryId, 'lib');
    expect(model.name, 'Favorites');
    expect(model.memberComicIds, <String>['a', 'b']);
    expect(model.memberCount, 2);
  });
}
