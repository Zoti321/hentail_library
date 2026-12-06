import 'package:hentai_library/features/comic_collection/domain/comic_collection_repository.dart';
import 'package:hentai_library/features/comic_collection/infrastructure/repositories/comic_collection_repository_impl.dart';

ComicCollectionRepository createComicCollectionRepository() =>
    const ComicCollectionRepositoryImpl();
