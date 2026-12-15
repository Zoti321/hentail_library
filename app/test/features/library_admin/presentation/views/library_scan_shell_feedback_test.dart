import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_admin_state_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/scan_library_controller.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_scan_shell_feedback.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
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

SyncLibraryProgress _doneProgress({required int added}) => (
  phase: SyncLibraryPhase.done,
  route: SyncLibraryRoute.withRoots,
  currentLibraryId: null,
  queuedLibraryIds: const <String>{},
  currentPath: null,
  acceptedTotal: added,
  counts: emptyLibrarySyncCounts(),
  removedCount: 0,
  addedCount: added,
  keptCount: null,
  migratedCount: 0,
  thumbnailTotal: null,
  thumbnailDone: null,
  thumbnailFailedCount: null,
  errorMessage: null,
);

class _HarnessScanController extends ScanLibraryController {
  _HarnessScanController(this._initial);

  final ScanLibraryState _initial;

  @override
  ScanLibraryState build() => _initial;

  void finishSilent({SyncLibraryProgress? progress}) {
    state = state.copyWith(
      running: false,
      targetLibraryId: null,
      progress: progress ?? state.progress,
    );
  }
}

List<Override> _overrides(_HarnessScanController Function() createScan) =>
    <Override>[
      librariesStateProvider.overrideWithValue(
        const AsyncData<LibrariesState>(
          LibrariesState(libraries: <LocalLibrary>[_imageSetLibrary]),
        ),
      ),
      scanLibraryControllerProvider.overrideWith(createScan),
    ];

void main() {
  group('isImageSetScanTarget', () {
    test('true when target is an image_set library', () {
      expect(
        isImageSetScanTarget(
          const LibrariesState(libraries: <LocalLibrary>[_imageSetLibrary]),
          'img-1',
        ),
        isTrue,
      );
    });

    test('false for comic target, missing id, or null libraries', () {
      expect(
        isImageSetScanTarget(
          const LibrariesState(
            libraries: <LocalLibrary>[_imageSetLibrary, _comicLibrary],
          ),
          'comic-1',
        ),
        isFalse,
      );
      expect(
        isImageSetScanTarget(
          const LibrariesState(libraries: <LocalLibrary>[_imageSetLibrary]),
          null,
        ),
        isFalse,
      );
      expect(isImageSetScanTarget(null, 'img-1'), isFalse);
    });
  });

  testWidgets(
    'silent image-set sync completion shows image-set toast without WidgetRef in listen',
    (WidgetTester tester) async {
      late _HarnessScanController scan;
      await pumpLocalizedApp(
        tester,
        wrapProviderScope: true,
        locale: const Locale('zh'),
        overrides: _overrides(
          () => scan = _HarnessScanController(
            ScanLibraryState(
              running: true,
              silent: true,
              targetLibraryId: 'img-1',
              progress: _doneProgress(added: 6564),
            ),
          ),
        ),
        home: const Scaffold(body: LibraryScanShellFeedback()),
      );
      await tester.pump();

      scan.finishSilent(progress: _doneProgress(added: 6564));
      await tester.pump();

      final BuildContext context = tester.element(
        find.byType(LibraryScanShellFeedback),
      );
      final AppLocalizations l10n = AppLocalizations.of(context);
      expect(find.byType(M3ESnackbar), findsOneWidget);
      expect(
        find.text(l10n.imageSetLibrarySyncSuccess(6564, 0)),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'silent completion after feedback unmount does not throw on disposed ref',
    (WidgetTester tester) async {
      late _HarnessScanController scan;
      final ProviderContainer container = ProviderContainer(
        overrides: _overrides(
          () => scan = _HarnessScanController(
            const ScanLibraryState(
              running: true,
              silent: true,
              targetLibraryId: 'img-1',
            ),
          ),
        ),
      );
      addTearDown(container.dispose);

      Widget shell(Widget home) => UncontrolledProviderScope(
        container: container,
        child: buildLocalizedTestMaterialApp(home: home),
      );

      await tester.pumpWidget(
        shell(const Scaffold(body: LibraryScanShellFeedback())),
      );
      await tester.pump();

      // Tear down shell feedback while a silent scan is still "running".
      await tester.pumpWidget(shell(const SizedBox.shrink()));
      await tester.pump();

      // Completing after unmount must not touch a disposed WidgetRef.
      expect(() => scan.finishSilent(), returnsNormally);
      await tester.pump();
    },
  );
}
