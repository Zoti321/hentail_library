import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_scan_progress_presentation.dart';
import 'package:hentai_library/l10n/app_localizations_en.dart';
import 'package:test/test.dart';

SyncLibraryProgress _progress({
  required SyncLibraryPhase phase,
  int acceptedTotal = 0,
  int? thumbnailTotal,
  int? thumbnailDone,
}) {
  return (
    phase: phase,
    route: SyncLibraryRoute.withRoots,
    currentPath: null,
    acceptedTotal: acceptedTotal,
    counts: emptyLibrarySyncCounts(),
    removedCount: null,
    addedCount: null,
    keptCount: null,
    migratedCount: null,
    thumbnailTotal: thumbnailTotal,
    thumbnailDone: thumbnailDone,
    thumbnailFailedCount: null,
    errorMessage: null,
  );
}

void main() {
  test('libraryScanWithRootsStageIndex maps clearing through thumbnails', () {
    expect(
      libraryScanWithRootsStageIndex(
        _progress(phase: SyncLibraryPhase.clearingLibrary),
      ),
      0,
    );
    expect(
      libraryScanWithRootsStageIndex(
        _progress(phase: SyncLibraryPhase.scanning),
      ),
      1,
    );
    expect(
      libraryScanWithRootsStageIndex(
        _progress(phase: SyncLibraryPhase.writingDb),
      ),
      2,
    );
    expect(
      libraryScanWithRootsStageIndex(
        _progress(phase: SyncLibraryPhase.generatingThumbnails),
      ),
      3,
    );
  });

  test('libraryScanProgressCountLine uses thumbnails and accepted totals', () {
    final AppLocalizationsEn l10n = AppLocalizationsEn();
    expect(
      libraryScanProgressCountLine(
        l10n,
        _progress(
          phase: SyncLibraryPhase.generatingThumbnails,
          thumbnailTotal: 10,
          thumbnailDone: 4,
        ),
      ),
      '4 / 10',
    );
    expect(
      libraryScanProgressCountLine(
        l10n,
        _progress(phase: SyncLibraryPhase.scanning, acceptedTotal: 3),
      ),
      '3 files accepted',
    );
  });

  test('libraryScanAppliesToLibrary treats null target as sync-all', () {
    expect(
      libraryScanAppliesToLibrary(targetLibraryId: null, libraryId: 'a'),
      isTrue,
    );
    expect(
      libraryScanAppliesToLibrary(targetLibraryId: 'b', libraryId: 'a'),
      isFalse,
    );
  });
}
