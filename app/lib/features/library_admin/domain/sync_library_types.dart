// 同步漫画库任务专用进度快照（typedef record，不单独建 class）。

export 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';

/// 扫描 / 清空 / 写库 / 生成缩略图 / 结束 / 失败
enum SyncLibraryPhase {
  clearingLibrary,
  scanning,
  writingDb,
  generatingThumbnails,
  done,
  failed,
}

/// 无根无数据 / 无根已清空 / 有根扫描
enum SyncLibraryRoute { noRootsNoop, noRootsCleared, withRoots }

typedef LibrarySyncCounts = ({
  int dir,
  int zip,
  int cbz,
  int epub,
  int cbr,
  int rar,
  int cb7,
  int sevenZ,
  int pdf,
});

typedef SyncLibraryProgress = ({
  /// The Library currently being reconciled in the active sync run.
  String? currentLibraryId,

  /// Libraries remaining in the current all-Libraries run scope.
  Set<String> queuedLibraryIds,

  SyncLibraryPhase phase,
  SyncLibraryRoute route,
  String? currentPath,
  int acceptedTotal,
  LibrarySyncCounts counts,

  /// diff 应用统计；扫描中或未产生时为 null。
  int? removedCount,
  int? addedCount,
  int? keptCount,
  int? migratedCount,

  /// 缩略图预生成进度；非 [SyncLibraryPhase.generatingThumbnails] 时为 null。
  int? thumbnailTotal,
  int? thumbnailDone,
  int? thumbnailFailedCount,

  /// 失败文案，或远程库跳过（不可达/缺凭证）时的可理解提示。
  String? errorMessage,
});

LibrarySyncCounts emptyLibrarySyncCounts() => (
  dir: 0,
  zip: 0,
  cbz: 0,
  epub: 0,
  cbr: 0,
  rar: 0,
  cb7: 0,
  sevenZ: 0,
  pdf: 0,
);
