import 'package:hentai_library/features/library_admin/application/library_sync_exception.dart';
import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/infrastructure/frb/frb_error_mapper.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_port.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/library_repository.dart';
import 'package:hentai_library/src/rust/api/init.dart';
import 'package:hentai_library/src/rust/api/sync.dart' as rust;

/// Library sync 经 Rust FRB 执行；Dart 负责凭证注入与进度映射。
class SyncLibraryFrbAdapter implements SyncLibraryPort {
  SyncLibraryFrbAdapter({
    required this._libraryRepository,
    this.onSyncStarting,
  });
  final void Function(String?)? onSyncStarting;

  final LibraryRepository _libraryRepository;

  rust.SyncHandleDto? _activeHandle;

  @override
  Future<void> call({
    ScanMode scanMode = ScanMode.incremental,
    bool syncAll = false,
    String? targetLibraryId,
    String? planId,
    required bool Function() isCancelled,
    void Function(SyncLibraryProgress progress)? onProgress,
  }) async {
    if (planId == null) onSyncStarting?.call(syncAll ? null : targetLibraryId);
    final handle = rust.createSyncHandleFrb();
    _activeHandle = handle;
    Set<String> queuedLibraryIds = const <String>{};
    try {
      final credentials = await loadRemoteCredentialsForSync(
        libraryRepository: _libraryRepository,
        syncAll: syncAll,
        targetLibraryId: targetLibraryId,
      );
      if (isCancelled()) {
        rust.cancelSyncFrb(handle: handle);
        return;
      }
      await for (final rust.SyncLibraryProgressDto event in guardFrbStream(
        () => rust.syncLibraryFrb(
          handle: handle,
          scanMode: mapScanMode(scanMode),
          syncAll: syncAll,
          targetLibraryId: targetLibraryId,
          credentials: credentials,
          planId: planId,
        ),
        fallbackMessage: '漫画库同步失败',
      )) {
        if (isCancelled()) {
          rust.cancelSyncFrb(handle: handle);
          return;
        }
        if (event.phase == rust.SyncLibraryPhaseDto.failed) {
          throw LibrarySyncException(event.errorMessage ?? '漫画库同步失败');
        }
        final progress = mapRustSyncProgress(
          event,
          previousQueue: queuedLibraryIds,
        );
        queuedLibraryIds = progress.queuedLibraryIds;
        onProgress?.call(progress);
        if (event.phase == rust.SyncLibraryPhaseDto.done) {
          break;
        }
      }
    } on HentaiErrorDto catch (error, stackTrace) {
      Error.throwWithStackTrace(
        mapFrbError(error, fallbackMessage: '漫画库同步失败', stackTrace: stackTrace),
        stackTrace,
      );
    } finally {
      if (identical(_activeHandle, handle)) {
        _activeHandle = null;
      }
    }
  }

  @override
  void cancelActive() {
    final handle = _activeHandle;
    if (handle != null) {
      rust.cancelSyncFrb(handle: handle);
    }
  }
}

/// 从安全存储读取 Remote 密码，供 core WebDAV Basic 鉴权。
Future<List<rust.RemoteLibraryCredentialDto>> loadRemoteCredentialsForSync({
  required LibraryRepository libraryRepository,
  required bool syncAll,
  String? targetLibraryId,
}) async {
  final List<LocalLibrary> libraries = await libraryRepository.list();
  final String? scopedId = targetLibraryId;
  final List<rust.RemoteLibraryCredentialDto> out =
      <rust.RemoteLibraryCredentialDto>[];
  for (final LocalLibrary library in libraries) {
    if (!isRemoteLibrary(library)) {
      continue;
    }
    if (scopedId != null && library.libraryId != scopedId) {
      continue;
    }
    final String? password = await libraryRepository.readRemotePassword(
      library.libraryId,
    );
    if (password == null || password.isEmpty) {
      continue;
    }
    out.add(
      rust.RemoteLibraryCredentialDto(
        libraryId: library.libraryId,
        password: password,
      ),
    );
  }
  return out;
}

rust.SyncScanModeDto mapScanMode(ScanMode mode) {
  return switch (mode) {
    ScanMode.incremental => rust.SyncScanModeDto.incremental,
    ScanMode.full => rust.SyncScanModeDto.full,
  };
}

SyncLibraryProgress mapRustSyncProgress(
  rust.SyncLibraryProgressDto dto, {
  Set<String> previousQueue = const <String>{},
}) {
  return (
    currentLibraryId: dto.currentLibraryId,
    queuedLibraryIds: switch (dto.queuedLibraryIds) {
      null => previousQueue,
      final ids => Set<String>.unmodifiable(ids),
    },
    phase: _mapPhase(dto.phase),
    route: _mapRoute(dto.route),
    currentPath: dto.currentPath,
    acceptedTotal: dto.acceptedTotal,
    counts: (
      dir: dto.counts.dir,
      zip: dto.counts.zip,
      cbz: dto.counts.cbz,
      epub: dto.counts.epub,
      cbr: dto.counts.cbr,
      rar: dto.counts.rar,
      cb7: dto.counts.cb7,
      sevenZ: dto.counts.sevenz,
      pdf: dto.counts.pdf,
    ),
    removedCount: dto.removedCount,
    addedCount: dto.addedCount,
    keptCount: dto.keptCount,
    migratedCount: dto.migratedCount,
    thumbnailTotal: dto.thumbnailTotal,
    thumbnailDone: dto.thumbnailDone,
    thumbnailFailedCount: dto.thumbnailFailedCount,
    errorMessage: dto.errorMessage,
  );
}

SyncLibraryPhase _mapPhase(rust.SyncLibraryPhaseDto phase) {
  return switch (phase) {
    rust.SyncLibraryPhaseDto.clearingLibrary =>
      SyncLibraryPhase.clearingLibrary,
    rust.SyncLibraryPhaseDto.scanning => SyncLibraryPhase.scanning,
    rust.SyncLibraryPhaseDto.writingDb => SyncLibraryPhase.writingDb,
    rust.SyncLibraryPhaseDto.generatingThumbnails =>
      SyncLibraryPhase.generatingThumbnails,
    rust.SyncLibraryPhaseDto.done => SyncLibraryPhase.done,
    rust.SyncLibraryPhaseDto.failed => SyncLibraryPhase.failed,
  };
}

SyncLibraryRoute _mapRoute(rust.SyncLibraryRouteDto route) {
  return switch (route) {
    rust.SyncLibraryRouteDto.noRootsNoop => SyncLibraryRoute.noRootsNoop,
    rust.SyncLibraryRouteDto.noRootsCleared => SyncLibraryRoute.noRootsCleared,
    rust.SyncLibraryRouteDto.withRoots => SyncLibraryRoute.withRoots,
  };
}
