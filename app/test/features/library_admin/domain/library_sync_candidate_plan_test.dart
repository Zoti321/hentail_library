import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';

LibrarySyncCandidatePlan _planWithAmbiguous({
  required List<SyncPlanAmbiguousPair> pairs,
}) {
  return LibrarySyncCandidatePlan(
    libraryId: 'lib-1',
    adds: const <SyncPlanComicRef>[],
    removes: const <SyncPlanComicRef>[],
    eligibleMigrations: const <SyncPlanMigration>[],
    confirmedMigrations: const <SyncPlanMigration>[],
    ambiguousMigrations: <SyncPlanAmbiguousBucket>[
      SyncPlanAmbiguousBucket(
        resourceType: 'zip',
        digest: 'digest-1',
        pairs: pairs,
      ),
    ],
  );
}

void main() {
  group('pendingAmbiguousPairCount', () {
    test('counts only pending pairs across buckets', () {
      final LibrarySyncCandidatePlan plan = LibrarySyncCandidatePlan(
        libraryId: 'lib-1',
        adds: const <SyncPlanComicRef>[],
        removes: const <SyncPlanComicRef>[],
        eligibleMigrations: const <SyncPlanMigration>[],
        confirmedMigrations: const <SyncPlanMigration>[],
        ambiguousMigrations: <SyncPlanAmbiguousBucket>[
          SyncPlanAmbiguousBucket(
            resourceType: 'zip',
            digest: 'a',
            pairs: const <SyncPlanAmbiguousPair>[
              SyncPlanAmbiguousPair(
                fromComicId: 'f1',
                toComicId: 't1',
                fromPath: '/a',
                toPath: '/b',
                status: PathMigrationPairStatus.pending,
              ),
              SyncPlanAmbiguousPair(
                fromComicId: 'f2',
                toComicId: 't2',
                fromPath: '/c',
                toPath: '/d',
                status: PathMigrationPairStatus.confirmed,
              ),
            ],
          ),
          SyncPlanAmbiguousBucket(
            resourceType: 'cbz',
            digest: 'b',
            pairs: const <SyncPlanAmbiguousPair>[
              SyncPlanAmbiguousPair(
                fromComicId: 'f3',
                toComicId: 't3',
                fromPath: '/e',
                toPath: '/f',
                status: PathMigrationPairStatus.pending,
              ),
            ],
          ),
        ],
      );

      expect(plan.pendingAmbiguousPairCount, 2);
      expect(plan.hasPendingAmbiguous, isTrue);
    });

    test('is zero when no pending pairs', () {
      final LibrarySyncCandidatePlan plan = _planWithAmbiguous(
        pairs: const <SyncPlanAmbiguousPair>[
          SyncPlanAmbiguousPair(
            fromComicId: 'f1',
            toComicId: 't1',
            fromPath: '/a',
            toPath: '/b',
            status: PathMigrationPairStatus.rejected,
          ),
        ],
      );

      expect(plan.pendingAmbiguousPairCount, 0);
      expect(plan.hasPendingAmbiguous, isFalse);
    });
  });

  group('withPairStatus', () {
    test('updates matching pair and leaves others intact', () {
      final LibrarySyncCandidatePlan before = _planWithAmbiguous(
        pairs: const <SyncPlanAmbiguousPair>[
          SyncPlanAmbiguousPair(
            fromComicId: 'f1',
            toComicId: 't1',
            fromPath: '/a',
            toPath: '/b',
            status: PathMigrationPairStatus.pending,
          ),
          SyncPlanAmbiguousPair(
            fromComicId: 'f2',
            toComicId: 't2',
            fromPath: '/c',
            toPath: '/d',
            status: PathMigrationPairStatus.pending,
          ),
        ],
      );

      final LibrarySyncCandidatePlan after = before.withPairStatus(
        fromComicId: 'f1',
        toComicId: 't1',
        status: PathMigrationPairStatus.confirmed,
      );

      final List<SyncPlanAmbiguousPair> pairs =
          after.ambiguousMigrations.single.pairs;
      expect(pairs[0].status, PathMigrationPairStatus.confirmed);
      expect(pairs[1].status, PathMigrationPairStatus.pending);
      expect(after.pendingAmbiguousPairCount, 1);
      expect(before.pendingAmbiguousPairCount, 2);
    });
  });

  group('pathMigrationPairStatusFromWire', () {
    test('maps known status strings', () {
      expect(
        pathMigrationPairStatusFromWire('confirmed'),
        PathMigrationPairStatus.confirmed,
      );
      expect(
        pathMigrationPairStatusFromWire('rejected'),
        PathMigrationPairStatus.rejected,
      );
      expect(
        pathMigrationPairStatusFromWire('pending'),
        PathMigrationPairStatus.pending,
      );
      expect(
        pathMigrationPairStatusFromWire('unknown'),
        PathMigrationPairStatus.pending,
      );
    });
  });
}
