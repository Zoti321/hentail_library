import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/public/ui/l10n/library_admin_l10n.dart';

/// Whether [targetLibraryId] from sync activity applies to [libraryId] (null = all).
bool libraryScanAppliesToLibrary({
  required String? targetLibraryId,
  required String libraryId,
}) {
  return targetLibraryId == null || targetLibraryId == libraryId;
}

/// Coarse with-roots pipeline step for a compact stage indicator (0–3); null if N/A.
int? libraryScanWithRootsStageIndex(SyncLibraryProgress progress) {
  if (progress.route != SyncLibraryRoute.withRoots) {
    return null;
  }
  return switch (progress.phase) {
    SyncLibraryPhase.clearingLibrary => 0,
    SyncLibraryPhase.scanning => 1,
    SyncLibraryPhase.writingDb => 2,
    SyncLibraryPhase.generatingThumbnails => 3,
    SyncLibraryPhase.done => null,
    SyncLibraryPhase.failed => null,
  };
}

/// Secondary count line for shell / home sync status (thumbnails or accepted files).
String? libraryScanProgressCountLine(
  AppLocalizations l10n,
  SyncLibraryProgress progress,
) {
  if (progress.phase == SyncLibraryPhase.generatingThumbnails) {
    final int? total = progress.thumbnailTotal;
    final int? done = progress.thumbnailDone;
    if (total != null && total > 0 && done != null) {
      return l10n.scanDialogProgressCount(
        done: done,
        total: total,
        failed: progress.thumbnailFailedCount ?? 0,
      );
    }
    return null;
  }
  if (progress.phase == SyncLibraryPhase.scanning &&
      progress.acceptedTotal > 0) {
    return l10n.scanAcceptedFilesCount(progress.acceptedTotal);
  }
  return null;
}

/// Primary label while a library row is syncing (phase when known).
String homeLibraryScanStatusLabel(
  AppLocalizations l10n, {
  required SyncLibraryProgress? progress,
}) {
  if (progress != null) {
    return l10n.scanDialogRunningPhaseLabel(progress);
  }
  return l10n.homeLibraryScanInProgressHint;
}
