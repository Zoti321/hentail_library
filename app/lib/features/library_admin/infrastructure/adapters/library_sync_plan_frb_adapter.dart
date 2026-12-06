import 'dart:typed_data';

import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_plan_port.dart';
import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/src/rust/api/sync.dart' as rust;
import 'package:hentai_library/src/rust/api/thumbnail.dart' as thumbnails;

Future<Uint8List?> previewSyncPlanCover({
  required String libraryId,
  required String comicId,
  required String path,
}) => thumbnails.previewSyncCoverFrb(
  libraryId: libraryId,
  comicId: comicId,
  path: path,
);

/// FRB adapter for comic sync candidate plan preview and migration decisions.
class LibrarySyncPlanFrbAdapter implements LibrarySyncPlanPort {
  const LibrarySyncPlanFrbAdapter();

  @override
  Future<LibrarySyncCandidatePlan> preview({required String libraryId}) {
    return guardFrb(
      () async => mapLibrarySyncCandidatePlan(
        await rust.previewLibrarySyncPlanFrb(libraryId: libraryId),
      ),
      fallbackMessage: '预览同步计划失败',
    );
  }

  @override
  Future<void> confirmPathMigration({
    required String libraryId,
    required String fromComicId,
    required String toComicId,
  }) {
    return guardFrb(
      () => rust.confirmPathMigrationFrb(
        libraryId: libraryId,
        fromComicId: fromComicId,
        toComicId: toComicId,
      ),
      fallbackMessage: '确认路径迁移失败',
    );
  }

  @override
  Future<void> rejectPathMigration({
    required String libraryId,
    required String fromComicId,
    required String toComicId,
  }) {
    return guardFrb(
      () => rust.rejectPathMigrationFrb(
        libraryId: libraryId,
        fromComicId: fromComicId,
        toComicId: toComicId,
      ),
      fallbackMessage: '拒绝路径迁移失败',
    );
  }
}

LibrarySyncCandidatePlan mapLibrarySyncCandidatePlan(
  rust.LibrarySyncCandidatePlanDto dto,
) {
  return LibrarySyncCandidatePlan(
    libraryId: dto.libraryId,
    adds: dto.adds.map(_mapComicRef).toList(),
    removes: dto.removes.map(_mapComicRef).toList(),
    eligibleMigrations: dto.eligibleMigrations.map(_mapMigration).toList(),
    ambiguousMigrations: dto.ambiguousMigrations.map(_mapAmbiguous).toList(),
    confirmedMigrations: dto.confirmedMigrations.map(_mapMigration).toList(),
  );
}

SyncPlanComicRef _mapComicRef(rust.SyncPlanComicRefDto dto) {
  return SyncPlanComicRef(comicId: dto.comicId, path: dto.path);
}

SyncPlanMigration _mapMigration(rust.SyncPlanMigrationDto dto) {
  return SyncPlanMigration(
    fromComicId: dto.fromComicId,
    toComicId: dto.toComicId,
    fromPath: dto.fromPath,
    toPath: dto.toPath,
    resourceType: dto.resourceType,
    digest: dto.digest,
  );
}

SyncPlanAmbiguousBucket _mapAmbiguous(rust.SyncPlanAmbiguousDto dto) {
  return SyncPlanAmbiguousBucket(
    resourceType: dto.resourceType,
    digest: dto.digest,
    pairs: dto.pairs
        .map(
          (rust.SyncPlanAmbiguousPairDto pair) => SyncPlanAmbiguousPair(
            fromComicId: pair.fromComicId,
            toComicId: pair.toComicId,
            fromPath: pair.fromPath,
            toPath: pair.toPath,
            status: pathMigrationPairStatusFromWire(pair.status),
          ),
        )
        .toList(),
  );
}
