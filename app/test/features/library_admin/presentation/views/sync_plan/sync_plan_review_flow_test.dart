import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/home/public/providers/home_library_stats_stream.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_plan_port.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_sync_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/library_management_commands.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/l10n/app_localizations_zh.dart';

import '../../../../../../widgetbook/lab/theme/md3e_theme.dart';
import '../../../../../support/pump_localized_app.dart';

class _Plans extends Fake implements LibrarySyncPlanPort {
  final updates = StreamController<List<SyncPlanStatus>>.broadcast();
  final applied = <SyncPlanKey>[];
  final cancelled = <SyncPlanKey>[];
  final discarded = <SyncPlanKey>[];
  bool empty = false;
  SyncPlanStatus? status;
  @override
  SyncPlanStatus ensure(String libraryId, ScanMode mode) =>
      status ??= SyncPlanStatus((
        libraryId: libraryId,
        mode: mode,
        id: 'reviewed',
      ), SyncPlanPhase.generating);
  @override
  Stream<List<SyncPlanStatus>> watch() => updates.stream;
  void ready() {
    status = SyncPlanStatus(status!.key, SyncPlanPhase.ready);
    updates.add([status!]);
  }

  @override
  Future<LibrarySyncCandidatePlan> read(SyncPlanKey key) async =>
      LibrarySyncCandidatePlan(
        libraryId: key.libraryId,
        adds: [if (!empty) const SyncPlanComicRef(comicId: '1', path: 'a.cbz')],
        removes: const [],
        eligibleMigrations: const [],
        ambiguousMigrations: const [],
        confirmedMigrations: const [],
      );
  @override
  Future<void> apply(SyncPlanKey key) async {
    applied.add(key);
  }

  @override
  void cancel(SyncPlanKey key) {
    cancelled.add(key);
    status = SyncPlanStatus(key, SyncPlanPhase.cancelled);
    updates.add([status!]);
  }

  @override
  void discard(SyncPlanKey key) {
    discarded.add(key);
  }
}

LocalLibrary _library(String id) => (
  libraryId: id,
  kind: id == 'remote' ? 'remote' : 'local',
  catalogKind: id == 'images' ? 'image_set' : 'comic',
  rootPath: id,
  name: id,
  enabledResourceFormatCategories: const [],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);
void main() {
  final l10n = AppLocalizationsZh();
  late _Plans plans;
  late List<String> scans;
  Future<void> mount(WidgetTester tester) async {
    plans = _Plans();
    scans = [];
    addTearDown(plans.updates.close);
    final theme = buildThemeData();
    await pumpLocalizedApp(
      tester,
      theme: materialThemeFromM3e(theme),
      overrides: [
        libraryManagementCommandsProvider.overrideWith(
          createLibraryManagementCommands,
        ),
        librarySyncPlanPortProvider.overrideWithValue(plans),
        homeLibraryStatsStreamProvider.overrideWith(
          (ref) => const Stream.empty(),
        ),
        libraryMetadataRefreshTargetLibraryIdStateProvider.overrideWithValue(
          null,
        ),
        librarySyncStateProvider.overrideWithValue((
          running: false,
          cancelled: false,
          targetLibraryId: null,
          error: null,
          progress: null,
        )),
        localFilesystemAccessProvider.overrideWithValue(() async {}),
        syncPlanCoverPreviewProvider.overrideWithValue(
          ({required libraryId, required comicId, required path}) async => null,
        ),
        librariesStateProvider.overrideWithValue(
          AsyncData(
            LibrariesState(
              libraries: ['local', 'remote', 'images'].map(_library).toList(),
            ),
          ),
        ),
        startLibraryScanCommandProvider.overrideWithValue(({
          mode = ScanMode.incremental,
          syncAll = false,
          targetLibraryId,
          silent = false,
        }) async {
          scans.add(syncAll ? 'all' : targetLibraryId!);
        }),
      ],
      home: ThemeScope(
        m3e: theme,
        child: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final commands = ref.read(libraryManagementCommandsProvider);
              return ListView(
                children: [
                  for (final id in ['local', 'remote', 'images'])
                    TextButton(
                      onPressed: () => commands.scanLibrary(
                        context,
                        id,
                        mode: id == 'remote'
                            ? ScanMode.full
                            : ScanMode.incremental,
                      ),
                      child: Text(id),
                    ),
                  TextButton(
                    onPressed: () => commands.scanAllLibraries(),
                    child: const Text('all'),
                  ),
                  const HomeLibraryManagementPanel(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  testWidgets(
    'leave a remote deep scan and apply the same plan when reopened',
    (tester) async {
      await mount(tester);
      await tester.tap(find.widgetWithText(TextButton, 'remote'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.syncPlanBackground));
      await tester.pumpAndSettle();
      plans.ready();
      await tester.pumpAndSettle();
      expect(find.text(l10n.syncPlanReviewTitle), findsNothing);
      expect(plans.cancelled, isEmpty);
      await tester.tap(find.text(l10n.syncPlanReady));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.syncPlanReviewConfirmSync));
      await tester.pumpAndSettle();
      expect(plans.applied, [
        (libraryId: 'remote', mode: ScanMode.full, id: 'reviewed'),
      ]);
      expect(scans, isEmpty);
    },
  );
  testWidgets('Home can cancel generation or discard a ready plan', (
    tester,
  ) async {
    await mount(tester);
    final key = plans.ensure('remote', ScanMode.full).key;
    plans.updates.add([plans.status!]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l10n.syncPlanCancel));
    await tester.pumpAndSettle();
    expect(plans.cancelled, [key]);
    expect(find.text(l10n.syncPlanReviewLoading), findsNothing);
    plans.status = null;
    final next = plans.ensure('local', ScanMode.incremental).key;
    plans.ready();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(l10n.syncPlanDiscard));
    await tester.pumpAndSettle();
    expect(plans.discarded, [next]);
    expect(plans.applied, isEmpty);
    expect(scans, isEmpty);
  });
  testWidgets('empty incremental plan closes with feedback and skips sync', (
    tester,
  ) async {
    await mount(tester);
    plans.empty = true;
    await tester.tap(find.widgetWithText(TextButton, 'local'));
    await tester.pumpAndSettle();
    plans.ready();
    await tester.pumpAndSettle();
    expect(find.text(l10n.syncPlanEmpty), findsOneWidget);
    expect(plans.discarded.single.mode, ScanMode.incremental);
    expect(scans, isEmpty);
    expect(plans.applied, isEmpty);
  });
  testWidgets('image set and sync-all keep direct execution', (tester) async {
    await mount(tester);
    await tester.tap(find.widgetWithText(TextButton, 'images'));
    await tester.tap(find.text('all'));
    await tester.pumpAndSettle();
    expect(scans, ['images', 'all']);
    expect(plans.status, isNull);
  });
}
