import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_admin_state_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/scan_library_controller.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_scan_shell_progress.dart';
import 'package:hentai_library/features/library_admin/public/ui/l10n/library_admin_l10n.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

const LocalLibrary _imageSetLibrary = (
  libraryId: 'img-1',
  kind: 'local',
  catalogKind: 'image_set',
  rootPath: r'E:\gallery',
  name: 'Gallery',
  enabledResourceFormatCategories: <ResourceFormatCategory>[],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);

const LocalLibrary _comicLibrary = (
  libraryId: 'comic-1',
  kind: 'local',
  catalogKind: 'comic',
  rootPath: r'E:\comics',
  name: 'Comics',
  enabledResourceFormatCategories: <ResourceFormatCategory>[],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 1,
);

SyncLibraryProgress _scanningProgress() => (
  currentLibraryId: 'img-1',
  queuedLibraryIds: const {'comic-1'},
  phase: SyncLibraryPhase.scanning,
  route: SyncLibraryRoute.withRoots,
  currentPath: '/a.zip',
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
);

class _RunningScanController extends ScanLibraryController {
  @override
  ScanLibraryState build() => ScanLibraryState(
    running: true,
    silent: true,
    progress: _scanningProgress(),
  );
}

void main() {
  testWidgets(
    'silent sync-all names active library, shows phase/count and cancels the run',
    (tester) async {
      var cancelled = false;

      await pumpLocalizedApp(
        tester,
        wrapProviderScope: true,
        locale: const Locale('zh'),
        overrides: <Override>[
          scanLibraryControllerProvider.overrideWith(
            _RunningScanController.new,
          ),
          librariesStateProvider.overrideWithValue(
            const AsyncData(
              LibrariesState(libraries: [_comicLibrary, _imageSetLibrary]),
            ),
          ),
          cancelLibraryScanCommandProvider.overrideWithValue(
            () => cancelled = true,
          ),
        ],
        home: const Align(
          child: SizedBox(width: 360, child: LibraryScanShellProgress()),
        ),
      );
      await tester.pump();

      final BuildContext context = tester.element(
        find.byType(LibraryScanShellProgress),
      );
      final AppLocalizations l10n = AppLocalizations.of(context);
      expect(
        find.text(l10n.scanDialogRunningPhaseLabel(_scanningProgress())),
        findsOneWidget,
      );

      expect(find.text('Gallery'), findsOneWidget);
      expect(find.text('Comics'), findsNothing);
      expect(find.text(l10n.scanAcceptedFilesCount(2)), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Gallery')).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.text(l10n.scanAcceptedFilesCount(2))).dy,
        ),
      );
      await tester.tap(find.text('取消全部同步'));
      await tester.pump();

      expect(cancelled, isTrue);
    },
  );

  testWidgets('hidden when scan idle', (tester) async {
    await pumpLocalizedApp(
      tester,
      wrapProviderScope: true,
      overrides: <Override>[
        scanLibraryControllerProvider.overrideWith(
          _IdleScanLibraryController.new,
        ),
      ],
      home: const LibraryScanShellProgress(),
    );
    await tester.pump();

    expect(find.text('取消扫描'), findsNothing);
  });
}

class _IdleScanLibraryController extends ScanLibraryController {
  @override
  ScanLibraryState build() => const ScanLibraryState();
}
