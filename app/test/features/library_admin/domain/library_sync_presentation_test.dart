import 'package:test/test.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_presentation.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';

SyncLibraryProgress _middle() => (
  currentLibraryId: 'b',
  queuedLibraryIds: const {'c'},
  phase: SyncLibraryPhase.scanning,
  route: SyncLibraryRoute.withRoots,
  currentPath: null,
  acceptedTotal: 1,
  counts: emptyLibrarySyncCounts(),
  removedCount: null,
  addedCount: null,
  keptCount: null,
  migratedCount: null,
  thumbnailTotal: null,
  thumbnailDone: null,
  thumbnailFailedCount: null,
  errorMessage: null,
);

void main() {
  test('all-libraries run only queues the actual remainder', () {
    final activity = LibrarySyncActivity.fromRun(
      running: true,
      targetLibraryId: null,
      progress: _middle(),
    );
    expect(activity.activeLibraryId, 'b');
    expect(activity.statusFor('a'), LibrarySyncRowStatus.idle);
    expect(activity.statusFor('b'), LibrarySyncRowStatus.syncing);
    expect(activity.statusFor('c'), LibrarySyncRowStatus.queued);
    expect(activity.statusFor('outside'), LibrarySyncRowStatus.idle);
    expect(activity.running, isTrue);
  });
  test('without a progress event only a known single target is active', () {
    final single = LibrarySyncActivity.fromRun(
      running: true,
      targetLibraryId: 'a',
      progress: null,
    );
    expect(single.statusFor('a'), LibrarySyncRowStatus.syncing);
    expect(single.statusFor('b'), LibrarySyncRowStatus.idle);
    final starting = LibrarySyncActivity.fromRun(
      running: true,
      targetLibraryId: null,
      progress: null,
    );
    expect(starting.statusFor('b'), LibrarySyncRowStatus.idle);
    expect(starting.statusFor(null), LibrarySyncRowStatus.idle);
  });
  test('cancel or completion clears retained progress and unlocks sync', () {
    final stopped = LibrarySyncActivity.fromRun(
      running: false,
      targetLibraryId: null,
      progress: _middle(),
    );
    expect(stopped.running, isFalse);
    expect(stopped.activeLibraryId, isNull);
    expect(stopped.statusFor('b'), LibrarySyncRowStatus.idle);
    expect(stopped.statusFor('c'), LibrarySyncRowStatus.idle);
  });
}
