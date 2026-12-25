import 'package:eromi/features/comic/domain/comic_reading_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final comicReadingStatusRepositoryProvider =
    Provider<ComicReadingStatusRepository>(
      (ref) =>
          throw UnimplementedError('comicReadingStatusRepositoryProvider 未注入'),
    );

final comicReadingStatusProvider = FutureProvider.autoDispose
    .family<ComicReadingStatus?, String>(
      (ref, comicId) =>
          ref.watch(comicReadingStatusRepositoryProvider).getStatus(comicId),
    );
