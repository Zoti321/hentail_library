import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';

enum LibrarySyncRowStatus { idle, syncing, queued }

/// Separates the Library sync run scope from the Active Library sync target.
/// Only the core knows which Libraries remain after skips and completed work.
class LibrarySyncActivity {
  const LibrarySyncActivity.idle()
    : running = false,
      activeLibraryId = null,
      queuedLibraryIds = const {};

  const LibrarySyncActivity._(this.activeLibraryId, this.queuedLibraryIds)
    : running = true;

  factory LibrarySyncActivity.fromRun({
    required bool running,
    required String? targetLibraryId,
    required SyncLibraryProgress? progress,
  }) {
    if (!running) return const LibrarySyncActivity.idle();
    if (progress?.phase == SyncLibraryPhase.done ||
        progress?.phase == SyncLibraryPhase.failed) {
      return const LibrarySyncActivity._(null, {});
    }
    return LibrarySyncActivity._(
      progress?.currentLibraryId ?? targetLibraryId,
      targetLibraryId == null
          ? progress?.queuedLibraryIds ?? const {}
          : const {},
    );
  }

  final bool running;
  final String? activeLibraryId;
  final Set<String> queuedLibraryIds;

  LibrarySyncRowStatus statusFor(String? libraryId) {
    if (libraryId == null) return LibrarySyncRowStatus.idle;
    if (libraryId == activeLibraryId) return LibrarySyncRowStatus.syncing;
    return queuedLibraryIds.contains(libraryId)
        ? LibrarySyncRowStatus.queued
        : LibrarySyncRowStatus.idle;
  }
}
