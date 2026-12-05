import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';

/// Widgetbook / Lab sample for [SyncPlanReviewDialog].
abstract final class SyncPlanReviewPreviewData {
  /// One add, one remove, one eligible migration, two pending ambiguous pairs.
  static LibrarySyncCandidatePlan ambiguousPendingPlan() {
    return const LibrarySyncCandidatePlan(
      libraryId: 'lab-library-1',
      adds: <SyncPlanComicRef>[
        SyncPlanComicRef(
          comicId: 'lab-comic-add',
          path: r'D:\library\inbox\新作品.zip',
        ),
      ],
      removes: <SyncPlanComicRef>[
        SyncPlanComicRef(
          comicId: 'lab-comic-remove',
          path: r'D:\library\archive\已删除.cbz',
        ),
      ],
      eligibleMigrations: <SyncPlanMigration>[
        SyncPlanMigration(
          fromComicId: 'lab-comic-mig-from',
          toComicId: 'lab-comic-mig-to',
          fromPath: r'D:\library\series\vol01',
          toPath: r'D:\library\series\Vol 01',
          resourceType: 'folder',
          digest: 'digest-eligible-001',
        ),
      ],
      confirmedMigrations: <SyncPlanMigration>[],
      ambiguousMigrations: <SyncPlanAmbiguousBucket>[
        SyncPlanAmbiguousBucket(
          resourceType: 'archive',
          digest: 'deadbeefcafebabe',
          pairs: <SyncPlanAmbiguousPair>[
            SyncPlanAmbiguousPair(
              fromComicId: 'lab-amb-a-from',
              toComicId: 'lab-amb-a-to',
              fromPath: r'D:\library\dup\旧文件名.zip',
              toPath: r'D:\library\dup\新文件名.zip',
              status: PathMigrationPairStatus.pending,
            ),
            SyncPlanAmbiguousPair(
              fromComicId: 'lab-amb-b-from',
              toComicId: 'lab-amb-b-to',
              fromPath: r'D:\library\dup\另一旧名.cbz',
              toPath: r'D:\library\dup\另一新名.cbz',
              status: PathMigrationPairStatus.pending,
            ),
          ],
        ),
      ],
    );
  }
}
