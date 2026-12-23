import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';

typedef SyncPlanKey = ({String libraryId, ScanMode mode, String id});

enum SyncPlanPhase { generating, ready, failed, cancelled }

class SyncPlanStatus {
  const SyncPlanStatus(this.key, this.phase, {this.message});
  final SyncPlanKey key;
  final SyncPlanPhase phase;
  final String? message;
}

/// Library sync plan lifecycle and durable candidate decisions (ADR-0090).
abstract class LibrarySyncPlanPort {
  SyncPlanStatus ensure(String libraryId, ScanMode mode);
  Stream<List<SyncPlanStatus>> watch();
  void cancel(SyncPlanKey key);
  void discard(SyncPlanKey key);
  void invalidate(String? libraryId);
  Future<LibrarySyncCandidatePlan> read(SyncPlanKey key);
  Future<void> apply(SyncPlanKey key);

  Future<void> confirmPathMigration({
    required String libraryId,
    required String fromComicId,
    required String toComicId,
  });

  Future<void> rejectPathMigration({
    required String libraryId,
    required String fromComicId,
    required String toComicId,
  });
}
