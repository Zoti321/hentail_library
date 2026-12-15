import 'package:hentai_library/features/library_admin/application/library_sync_plan_sessions.dart';
import 'package:hentai_library/features/library_admin/domain/library_repository.dart';
import 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';
import 'package:hentai_library/features/library_admin/infrastructure/adapters/sync_library_frb_adapter.dart';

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

class LibrarySyncPlanFrbAdapter extends LibrarySyncPlanSessions {
  LibrarySyncPlanFrbAdapter({
    required this.repository,
    required this.applyReviewed,
  });
  final LibraryRepository repository;
  final Future<void> Function(SyncPlanKey) applyReviewed;

  @override
  String reserve(String libraryId, ScanMode mode) =>
      rust.startLibrarySyncPlanFrb(
        libraryId: libraryId,
        scanMode: mapScanMode(mode),
      );
  @override
  void release(SyncPlanKey key) =>
      rust.discardLibrarySyncPlanFrb(libraryId: key.libraryId, planId: key.id);
  @override
  Future<void> generate(SyncPlanKey key) async {
    final credentials = await loadRemoteCredentialsForSync(
      libraryRepository: repository,
      syncAll: false,
      targetLibraryId: key.libraryId,
    );
    await guardFrb(
      () => rust.generateLibrarySyncPlanFrb(
        libraryId: key.libraryId,
        planId: key.id,
        password: credentials.firstOrNull?.password,
      ),
      fallbackMessage: '生成同步计划失败',
    );
  }

  @override
  Future<LibrarySyncCandidatePlan> read(SyncPlanKey key) => guardFrb(
    () async => mapLibrarySyncCandidatePlan(
      await rust.readLibrarySyncPlanFrb(
        libraryId: key.libraryId,
        planId: key.id,
      ),
    ),
    fallbackMessage: '读取同步计划失败',
  );
  @override
  Future<void> apply(SyncPlanKey key) async {
    await applyReviewed(key);
    discard(key);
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
