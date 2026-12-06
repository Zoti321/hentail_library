import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic_trash/domain/comic_trash_reader_session_port.dart';
import 'package:hentai_library/features/comic_trash/domain/comic_trash_repository.dart';
import 'package:hentai_library/features/comic_trash/domain/trashed_comic.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_revisions.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

/// Trash / purge 前关闭阅读会话的读口 token（实现由 bootstrap 注入）。
final Provider<ComicTrashNativeReaderPort> comicTrashNativeReaderPortProvider =
    requiredProvider('comicTrashNativeReaderPortProvider');

final Provider<ComicTrashRepository> comicTrashRepositoryProvider =
    requiredProvider('comicTrashRepositoryProvider');

/// Media overview 只读 Comic trash 摘要（ADR-0070）；不含 purge。
final comicTrashMediaSummaryProvider =
    FutureProvider.autoDispose<TrashedComicCounts>((Ref ref) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      return ref.watch(comicTrashRepositoryProvider).countTrashed();
    });
