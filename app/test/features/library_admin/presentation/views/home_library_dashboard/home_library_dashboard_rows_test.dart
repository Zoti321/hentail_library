import 'package:hentai_library/features/library_admin/domain/library_sync_presentation.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_row_presentation.dart';
import 'package:hentai_library/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/home/public/home_library_stat.dart';
import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/home_library_dashboard_rows.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';

final DateTime _now = DateTime(2026, 11, 12, 12);

LocalLibrary _library({
  required String id,
  String kind = 'local',
  String catalogKind = 'comic',
  String name = '',
  String rootPath = '/lib/a',
  ScanInterval scanInterval = ScanInterval.disabled,
}) {
  return (
    libraryId: id,
    kind: kind,
    catalogKind: catalogKind,
    rootPath: rootPath,
    name: name,
    enabledResourceFormatCategories: const <ResourceFormatCategory>[],
    username: '',
    allowHttp: false,
    scanOnStartup: false,
    scanInterval: scanInterval,
    pinned: false,
    sidebarOrder: 0,
  );
}

void main() {
  test('空 stats 时漫画 / 系列数回落 0 且无健康提示', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[_library(id: 'a', name: '库 A')],
      stats: const <HomeLibraryStat>[],
      now: _now,
    );

    expect(rows, hasLength(1));
    expect(rows.single.comicCount, 0);
    expect(rows.single.seriesCount, 0);
    expect(rows.single.hint, HomeLibraryRowHint.none);
    expect(rows.single.displayName, '库 A');
  });

  test('stats 缺项时该库漫画数回落 0，有统计的库取实际值', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[
        _library(id: 'a'),
        _library(id: 'b'),
      ],
      stats: const <HomeLibraryStat>[
        HomeLibraryStat(libraryId: 'b', comicCount: 7, seriesCount: 3),
      ],
      now: _now,
    );

    expect(rows[0].comicCount, 0);
    expect(rows[1].comicCount, 7);
    expect(rows[1].seriesCount, 3);
  });

  test('图集库不展示漫画聚合且不产生健康提示', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[
        _library(
          id: 'img',
          catalogKind: 'image_set',
          scanInterval: ScanInterval.daily,
        ),
      ],
      stats: const <HomeLibraryStat>[
        HomeLibraryStat(libraryId: 'img', comicCount: 9, seriesCount: 2),
      ],
      now: _now,
    );

    expect(rows.single.catalogKind, HomeLibraryCatalogKind.imageSet);
    expect(rows.single.comicCount, 0);
    expect(rows.single.seriesCount, 0);
    expect(rows.single.hint, HomeLibraryRowHint.none);
  });

  test('includeImageSet=false 时过滤图集库行', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[
        _library(id: 'comic', name: '漫画'),
        _library(id: 'img', catalogKind: 'image_set', name: '图集'),
      ],
      stats: const <HomeLibraryStat>[],
      now: _now,
      includeImageSet: false,
    );

    expect(rows, hasLength(1));
    expect(rows.single.libraryId, 'comic');
    expect(rows.single.catalogKind, HomeLibraryCatalogKind.comic);
  });

  test('远程库标记为 remote', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[_library(id: 'r', kind: 'remote')],
      stats: const <HomeLibraryStat>[
        HomeLibraryStat(libraryId: 'r', comicCount: 1, seriesCount: 0),
      ],
      now: _now,
    );

    expect(rows.single.kind, HomeLibraryKind.remote);
  });

  test('无上次成功同步但有漫画时给出 syncWarning 且 staleDays 为空', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[
        _library(id: 'a', scanInterval: ScanInterval.daily),
      ],
      stats: const <HomeLibraryStat>[
        HomeLibraryStat(libraryId: 'a', comicCount: 4, seriesCount: 1),
      ],
      now: _now,
    );

    expect(rows.single.lastSyncedAt, isNull);
    expect(rows.single.hint, HomeLibraryRowHint.syncWarning);
    expect(rows.single.staleDays, isNull);
  });

  test('扫描中与元数据刷新进度只作用于匹配库', () {
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: <LocalLibrary>[
        _library(id: 'a'),
        _library(id: 'b'),
      ],
      stats: const <HomeLibraryStat>[],
      now: _now,
      activity: LibrarySyncActivity.fromRun(
        running: true,
        targetLibraryId: 'a',
        progress: null,
      ),
      metadataRefreshLibraryId: 'b',
    );

    expect(rows[0].scanInProgress, isTrue);
    expect(rows[1].scanInProgress, isFalse);
    expect(rows[0].metadataRefreshInProgress, isFalse);
    expect(rows[1].metadataRefreshInProgress, isTrue);
    expect(rows[1].busy, isTrue);
  });

  test('sync-all queues only remaining libraries and locks starts on finished rows', () {
    final rows = buildHomeLibraryDashboardRows(
      libraries: [
        _library(id: 'a'),
        _library(id: 'b'),
        _library(id: 'c', catalogKind: 'image_set'),
      ],
      stats: const [],
      now: _now,
      activity: LibrarySyncActivity.fromRun(
        running: true,
        targetLibraryId: null,
        progress: (
          currentLibraryId: 'b',
          queuedLibraryIds: const {'c'},
          phase: SyncLibraryPhase.scanning,
          route: SyncLibraryRoute.withRoots,
          currentPath: null,
          acceptedTotal: 2,
          counts: emptyLibrarySyncCounts(),
          removedCount: null,
          addedCount: null,
          keptCount: null,
          migratedCount: null,
          thumbnailTotal: null,
          thumbnailDone: null,
          thumbnailFailedCount: null,
          errorMessage: null,
        ),
      ),
    );
    final l10n = AppLocalizationsEn();
    expect(homeLibraryStatusLine(l10n, rows[0]), isNull);
    expect(rows[0].busy, isFalse);
    expect(rows[0].syncLocked, isTrue);
    expect(
      homeLibraryStatusLine(l10n, rows[1]),
      l10n.homeLibraryScanInProgressHint,
    );
    expect(homeLibraryStatusLine(l10n, rows[2]), l10n.librarySyncQueued);
  });
}
