import 'package:eromi/features/comic_trash/application/comic_trash_service.dart';
import 'package:eromi/features/comic_trash/public/providers/comic_trash_providers.dart';
import 'package:eromi/shared/presentation/providers/domain_event_bus_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'comic_trash_use_case_provider.g.dart';

@Riverpod(keepAlive: true)
ComicTrashService comicTrashService(Ref ref) => ComicTrashService(
  comicRepository: ref.read(comicTrashRepositoryProvider),
  readerSessionPort: ref.read(comicTrashNativeReaderPortProvider),
  events: ref.read(domainEventBusProvider),
);
