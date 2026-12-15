import 'package:hentai_library/features/library_admin/domain/library_sync_presentation.dart';
import 'package:hentai_library/features/home/public/home_library_stat.dart';
import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_row_health.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';

/// 库 → 首页仪表盘行映射（生产面板与 shell 适配器共用）。
///
/// When [includeImageSet] is false, Image set libraries are omitted from the
/// returned rows (data remains; UI entry is paused).
List<HomeLibraryDashboardRow> buildHomeLibraryDashboardRows({
  required List<LocalLibrary> libraries,
  required List<HomeLibraryStat> stats,
  required DateTime now,
  LibrarySyncActivity activity = const LibrarySyncActivity.idle(),
  String? metadataRefreshLibraryId,
  bool includeImageSet = true,
}) {
  final Map<String, HomeLibraryStat> statsById = <String, HomeLibraryStat>{
    for (final HomeLibraryStat stat in stats) stat.libraryId: stat,
  };
  return libraries
      .where(
        (LocalLibrary library) =>
            includeImageSet || !isImageSetLibrary(library),
      )
      .map((LocalLibrary library) {
        final HomeLibraryStat? stat = statsById[library.libraryId];
        final bool imageSet = isImageSetLibrary(library);
        final int comicCount = imageSet ? 0 : stat?.comicCount ?? 0;
        final DateTime? lastSyncedAt = stat?.lastSuccessfulSyncAt;
        final ({HomeLibraryRowHint hint, int? staleDays}) health = imageSet
            ? (hint: HomeLibraryRowHint.none, staleDays: null)
            : resolveHomeLibraryRowHealth(
                now: now,
                scanInterval: library.scanInterval,
                lastSuccessfulSyncAt: lastSyncedAt,
                comicCount: comicCount,
              );
        return HomeLibraryDashboardRow(
          libraryId: library.libraryId,
          displayName: localLibraryDisplayName(library),
          kind: isRemoteLibrary(library)
              ? HomeLibraryKind.remote
              : HomeLibraryKind.local,
          catalogKind: imageSet
              ? HomeLibraryCatalogKind.imageSet
              : HomeLibraryCatalogKind.comic,
          comicCount: comicCount,
          seriesCount: imageSet ? 0 : stat?.seriesCount ?? 0,
          lastSyncedAt: lastSyncedAt,
          hint: health.hint,
          staleDays: health.staleDays,
          syncStatus: activity.homeStatusFor(library.libraryId),
          metadataRefreshInProgress:
              metadataRefreshLibraryId == library.libraryId,
        );
      })
      .toList(growable: false);
}

/// Home rows and alert buttons distinguish idle availability from a run lock.
extension HomeLibrarySyncActivity on LibrarySyncActivity {
  HomeLibrarySyncStatus homeStatusFor(String id) => switch (statusFor(id)) {
    LibrarySyncRowStatus.syncing => HomeLibrarySyncStatus.syncing,
    LibrarySyncRowStatus.queued => HomeLibrarySyncStatus.queued,
    LibrarySyncRowStatus.idle =>
      running ? HomeLibrarySyncStatus.blocked : HomeLibrarySyncStatus.idle,
  };
}
