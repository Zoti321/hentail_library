import 'package:eromi/features/library_admin/infrastructure/repositories/library_repository_impl.dart';
import 'package:eromi/features/library_admin/domain/library_repository.dart';

LibraryRepository createLibraryRepository() => const LibraryRepositoryImpl();
