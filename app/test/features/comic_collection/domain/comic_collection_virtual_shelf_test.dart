import 'package:hentai_library/features/comic_collection/domain/comic_collection_virtual_shelf.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:test/test.dart';

void main() {
  test('buildComicCollectionsVirtualShelf groups and skips empty', () {
    const ComicUserCollection a = ComicUserCollection(
      collectionId: '1',
      libraryId: 'lib-a',
      name: 'Alpha',
      memberComicIds: <String>['x'],
    );
    const ComicUserCollection b = ComicUserCollection(
      collectionId: '2',
      libraryId: 'lib-b',
      name: 'Beta',
      memberComicIds: <String>[],
    );
    final List<ComicCollectionVirtualShelfEntry> shelf =
        buildComicCollectionsVirtualShelf(
          comicLibraries: <({String libraryId, String libraryName})>[
            (libraryId: 'lib-a', libraryName: 'Library A'),
            (libraryId: 'lib-b', libraryName: 'Library B'),
          ],
          collectionsByLibraryId: <String, List<ComicUserCollection>>{
            'lib-a': <ComicUserCollection>[a],
            'lib-b': <ComicUserCollection>[b],
            'lib-c': <ComicUserCollection>[],
          },
        );
    expect(shelf, hasLength(2));
    expect(shelf.first.libraryName, 'Library A');
    expect(shelf.first.collection.name, 'Alpha');
    expect(shelf.last.libraryName, 'Library B');
    expect(shelf.last.collection.name, 'Beta');
  });
}
