import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/features/library_admin/infrastructure/adapters/library_sync_plan_frb_adapter.dart';
import 'package:hentai_library/src/rust/api/sync.dart' as rust;

void main() {
  test('mapLibrarySyncCandidatePlan maps ambiguous pair status strings', () {
    const rust.LibrarySyncCandidatePlanDto dto =
        rust.LibrarySyncCandidatePlanDto(
          libraryId: 'lib-map-1',
          adds: <rust.SyncPlanComicRefDto>[
            rust.SyncPlanComicRefDto(comicId: 'add-1', path: '/add'),
          ],
          removes: <rust.SyncPlanComicRefDto>[],
          eligibleMigrations: <rust.SyncPlanMigrationDto>[],
          confirmedMigrations: <rust.SyncPlanMigrationDto>[],
          ambiguousMigrations: <rust.SyncPlanAmbiguousDto>[
            rust.SyncPlanAmbiguousDto(
              resourceType: 'zip',
              digest: 'digest-wire',
              pairs: <rust.SyncPlanAmbiguousPairDto>[
                rust.SyncPlanAmbiguousPairDto(
                  fromComicId: 'cf',
                  toComicId: 'ct',
                  fromPath: '/from-c',
                  toPath: '/to-c',
                  status: 'confirmed',
                ),
                rust.SyncPlanAmbiguousPairDto(
                  fromComicId: 'rf',
                  toComicId: 'rt',
                  fromPath: '/from-r',
                  toPath: '/to-r',
                  status: 'rejected',
                ),
                rust.SyncPlanAmbiguousPairDto(
                  fromComicId: 'pf',
                  toComicId: 'pt',
                  fromPath: '/from-p',
                  toPath: '/to-p',
                  status: 'pending',
                ),
                rust.SyncPlanAmbiguousPairDto(
                  fromComicId: 'uf',
                  toComicId: 'ut',
                  fromPath: '/from-u',
                  toPath: '/to-u',
                  status: 'unexpected',
                ),
              ],
            ),
          ],
        );

    final LibrarySyncCandidatePlan plan = mapLibrarySyncCandidatePlan(dto);

    expect(plan.libraryId, 'lib-map-1');
    expect(plan.adds, hasLength(1));
    expect(plan.adds.single.comicId, 'add-1');

    final List<SyncPlanAmbiguousPair> pairs =
        plan.ambiguousMigrations.single.pairs;
    expect(pairs[0].status, PathMigrationPairStatus.confirmed);
    expect(pairs[1].status, PathMigrationPairStatus.rejected);
    expect(pairs[2].status, PathMigrationPairStatus.pending);
    expect(pairs[3].status, PathMigrationPairStatus.pending);
    expect(plan.pendingAmbiguousPairCount, 2);
  });
}
