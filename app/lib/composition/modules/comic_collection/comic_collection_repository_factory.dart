import 'package:eromi/features/comic_collection/domain/comic_collection_repository.dart';
import 'package:eromi/features/comic_collection/infrastructure/repositories/comic_collection_repository_impl.dart';

ComicCollectionRepository createComicCollectionRepository() =>
    const ComicCollectionRepositoryImpl();
