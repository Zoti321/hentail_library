import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_admin_state_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/scan_library_controller.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_scan_shell_progress.dart';
import 'package:hentai_library/features/library_admin/public/ui/l10n/library_admin_l10n.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

SyncLibraryProgress _scanningProgress() => (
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
  ScanLibraryState build() =>
      ScanLibraryState(running: true, progress: _scanningProgress());
}

void main() {
  testWidgets('shows phase label and cancel invokes command', (tester) async {
    var cancelled = false;

    await pumpLocalizedApp(
      tester,
      wrapProviderScope: true,
      locale: const Locale('zh'),
      overrides: <Override>[
        scanLibraryControllerProvider.overrideWith(_RunningScanController.new),
        cancelLibraryScanCommandProvider.overrideWithValue(
          () => cancelled = true,
        ),
      ],
      home: const SizedBox(width: 400, child: LibraryScanShellProgress()),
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

    await tester.tap(find.text(l10n.libraryCancelScan));
    await tester.pump();

    expect(cancelled, isTrue);
  });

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
