import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';

/// Dry-run sync plan + ambiguous path-migration decisions (ADR-0073).
abstract class LibrarySyncPlanPort {
  Future<LibrarySyncCandidatePlan> preview({required String libraryId});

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
