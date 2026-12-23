import 'package:hentai_library/l10n/app_localizations_zh.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/library_scan_toasts.dart';
import 'package:test/test.dart';

SyncLibraryProgress _withRoots({
  required int added,
  required int removed,
  required int migrated,
  String? errorMessage,
}) {
  return (
    phase: SyncLibraryPhase.done,
    route: SyncLibraryRoute.withRoots,
    currentLibraryId: null,
    queuedLibraryIds: const <String>{},
    currentPath: null,
    acceptedTotal: added + removed + migrated,
    counts: emptyLibrarySyncCounts(),
    removedCount: removed,
    addedCount: added,
    keptCount: null,
    migratedCount: migrated,
    thumbnailTotal: null,
    thumbnailDone: null,
    thumbnailFailedCount: null,
    errorMessage: errorMessage,
  );
}

void main() {
  final AppLocalizationsZh l10n = AppLocalizationsZh();

  group('shouldShowLibraryScanCompletionToast', () {
    test('shows only when silent scan transitions running to idle', () {
      expect(
        shouldShowLibraryScanCompletionToast(
          previousSilent: true,
          previousRunning: true,
          nextRunning: false,
        ),
        isTrue,
      );
      expect(
        shouldShowLibraryScanCompletionToast(
          previousSilent: false,
          previousRunning: true,
          nextRunning: false,
        ),
        isFalse,
      );
      expect(
        shouldShowLibraryScanCompletionToast(
          previousSilent: true,
          previousRunning: true,
          nextRunning: true,
        ),
        isFalse,
      );
      expect(
        shouldShowLibraryScanCompletionToast(
          previousSilent: null,
          previousRunning: null,
          nextRunning: false,
        ),
        isFalse,
      );
    });
  });

  group('libraryScanCompletionMessage', () {
    test('stale plan asks for regeneration in the current locale', () {
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: 'Validation: sync_plan_stale',
          scanMode: ScanMode.full,
          progress: null,
          fromStartup: false,
          imageSetCatalog: false,
        )),
        l10n.syncPlanStale,
      );
    });

    test('startup success keeps zeros and marks startup source', () {
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: null,
          scanMode: ScanMode.incremental,
          progress: _withRoots(added: 0, removed: 0, migrated: 0),
          fromStartup: true,
          imageSetCatalog: false,
        )),
        '应用启动时扫描完成：新增 0，移除 0，迁移 0',
      );
    });

    test('manual success omits kept and reports migrated', () {
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: null,
          scanMode: ScanMode.incremental,
          progress: _withRoots(added: 2, removed: 1, migrated: 3),
          fromStartup: false,
          imageSetCatalog: false,
        )),
        '扫描完成：新增 2，移除 1，迁移 3',
      );
    });

    test('cancelled and error keep dedicated copy', () {
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: true,
          error: null,
          scanMode: ScanMode.incremental,
          progress: null,
          fromStartup: true,
          imageSetCatalog: false,
        )),
        l10n.libraryScanCancelledToast,
      );
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: 'boom',
          scanMode: ScanMode.incremental,
          progress: null,
          fromStartup: false,
          imageSetCatalog: false,
        )),
        'boom',
      );
    });

    test('remote skip warning uses progress error message', () {
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: null,
          scanMode: ScanMode.incremental,
          progress: _withRoots(
            added: 0,
            removed: 0,
            migrated: 0,
            errorMessage: '已跳过远程库',
          ),
          fromStartup: true,
          imageSetCatalog: false,
        )),
        '已跳过远程库',
      );
    });

    test('image set catalog uses image-set sync copy', () {
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: null,
          scanMode: ScanMode.incremental,
          progress: _withRoots(added: 3, removed: 1, migrated: 0),
          fromStartup: false,
          imageSetCatalog: true,
        )),
        '同步完成：新增 3，移除 1',
      );
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: true,
          error: null,
          scanMode: ScanMode.incremental,
          progress: null,
          fromStartup: false,
          imageSetCatalog: true,
        )),
        l10n.imageSetLibrarySyncCancelled,
      );
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: 'disk full',
          scanMode: ScanMode.incremental,
          progress: null,
          fromStartup: false,
          imageSetCatalog: true,
        )),
        '图集同步失败：disk full',
      );
      expect(
        libraryScanCompletionMessage(l10n, (
          cancelled: false,
          error: null,
          scanMode: ScanMode.incremental,
          progress: _withRoots(
            added: 1,
            removed: 0,
            migrated: 0,
            errorMessage: 'incomplete zip',
          ),
          fromStartup: false,
          imageSetCatalog: true,
        )),
        '同步完成，但有内容需要关注：incomplete zip',
      );
    });
  });
}
