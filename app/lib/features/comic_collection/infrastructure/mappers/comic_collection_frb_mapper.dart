import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/src/rust/api/comic_collection.dart' as rust;

ComicUserCollection comicUserCollectionFromFrb(rust.ComicCollectionFrbDto dto) =>
    ComicUserCollection(
      collectionId: dto.collectionId,
      libraryId: dto.libraryId,
      name: dto.name,
      memberComicIds: List<String>.from(dto.memberComicIds),
    );