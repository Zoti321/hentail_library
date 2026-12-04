import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/features/library_admin/presentation/views/sync_plan/sync_plan_review_dialog.dart';
import 'package:hentai_library/l10n/app_localizations_zh.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../../../../widgetbook/lab/theme/md3e_theme.dart';
import '../../../../../support/pump_localized_app.dart';

LibrarySyncCandidatePlan _twoPendingAmbiguousPlan() {
  return const LibrarySyncCandidatePlan(
    libraryId: 'test-lib',
    adds: <SyncPlanComicRef>[],
    removes: <SyncPlanComicRef>[],
    eligibleMigrations: <SyncPlanMigration>[],
    confirmedMigrations: <SyncPlanMigration>[],
    ambiguousMigrations: <SyncPlanAmbiguousBucket>[
      SyncPlanAmbiguousBucket(
        resourceType: 'zip',
        digest: 'deadbeefcafebabe',
        pairs: <SyncPlanAmbiguousPair>[
          SyncPlanAmbiguousPair(
            fromComicId: 'f1',
            toComicId: 't1',
            fromPath: r'D:\old\a.zip',
            toPath: r'D:\new\a.zip',
            status: PathMigrationPairStatus.pending,
          ),
          SyncPlanAmbiguousPair(
            fromComicId: 'f2',
            toComicId: 't2',
            fromPath: r'D:\old\b.zip',
            toPath: r'D:\new\b.zip',
            status: PathMigrationPairStatus.pending,
          ),
        ],
      ),
    ],
  );
}

M3EButton _dialogConfirmButton(WidgetTester tester, String label) {
  final Finder bar = find.byType(DialogActionBar);
  return tester.widget<M3EButton>(
    find.descendant(of: bar, matching: find.byType(M3EButton)).last,
  );
}

void main() {
  final AppLocalizationsZh l10n = AppLocalizationsZh();

  testWidgets('待处理歧义时禁用确认同步；全部确认后启用', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final LibrarySyncCandidatePlan plan = _twoPendingAmbiguousPlan();
    final M3EThemeData m3e = buildThemeData();

    await pumpLocalizedApp(
      tester,
      theme: materialThemeFromM3e(m3e),
      home: ThemeScope(
        m3e: m3e,
        child: Scaffold(
          body: Center(
            child: SyncPlanReviewDialog(
              initialPlan: plan,
              onConfirmPair: ({
                required String fromComicId,
                required String toComicId,
              }) async {},
              onRejectPair: ({
                required String fromComicId,
                required String toComicId,
              }) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.syncPlanReviewConfirmSyncDisabled), findsOneWidget);
    expect(
      _dialogConfirmButton(
        tester,
        l10n.syncPlanReviewConfirmSyncDisabled,
      ).onPressed,
      isNull,
    );

    final Finder pairConfirm = find.text(l10n.syncPlanReviewConfirmAction);
    expect(pairConfirm, findsNWidgets(2));

    await tester.ensureVisible(pairConfirm.first);
    await tester.pumpAndSettle();
    await tester.tap(pairConfirm.first);
    await tester.pumpAndSettle();

    expect(find.text(l10n.syncPlanReviewConfirmSyncDisabled), findsOneWidget);
    expect(pairConfirm, findsOneWidget);

    await tester.ensureVisible(pairConfirm);
    await tester.pumpAndSettle();
    await tester.tap(pairConfirm);
    await tester.pumpAndSettle();

    expect(find.text(l10n.syncPlanReviewConfirmSync), findsOneWidget);
    expect(
      _dialogConfirmButton(tester, l10n.syncPlanReviewConfirmSync).onPressed,
      isNotNull,
    );
  });
  testWidgets(
    'cover previews load on expansion, are cached, and tolerate errors',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var calls = 0;
      final m3e = buildThemeData();
      await pumpLocalizedApp(
        tester,
        theme: materialThemeFromM3e(m3e),
        home: ThemeScope(
          m3e: m3e,
          child: Scaffold(
            body: Center(
              child: SyncPlanReviewDialog(
                initialPlan: const LibrarySyncCandidatePlan(
                  libraryId: 'test-lib',
                  adds: [
                    SyncPlanComicRef(
                      comicId: 'new',
                      path: '/library/New comic.cbz',
                    ),
                  ],
                  removes: [],
                  eligibleMigrations: [],
                  ambiguousMigrations: [],
                  confirmedMigrations: [],
                ),
                previewCover:
                    ({
                      required libraryId,
                      required comicId,
                      required path,
                    }) async {
                      expect(libraryId, 'test-lib');
                      expect(comicId, 'new');
                      calls++;
                      throw StateError('unreadable resource');
                    },
                onConfirmPair: ({
                  required fromComicId,
                  required toComicId,
                }) async {},
                onRejectPair: ({
                  required fromComicId,
                  required toComicId,
                }) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(
        tester.widget<M3EDialog>(find.byType(M3EDialog)).bottomDivider,
        isFalse,
      );
      await tester.tap(find.text(l10n.syncPlanReviewDetailsTitle));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('New comic.cbz'), findsOneWidget);
      expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(DesktopHoverLabel)));
      await tester.pump(const Duration(milliseconds: 999));
      expect(find.text('/library/New comic.cbz'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2));
      expect(find.text('/library/New comic.cbz'), findsNWidgets(2));
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(find.text('/library/New comic.cbz'), findsOneWidget);
      await mouse.removePointer();
      expect(
        _dialogConfirmButton(tester, l10n.syncPlanReviewConfirmSync).onPressed,
        isNotNull,
      );
      await tester.tap(find.text(l10n.syncPlanReviewDetailsTitle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.syncPlanReviewDetailsTitle));
      await tester.pumpAndSettle();
      expect(calls, 1);
      tester.view.physicalSize = const Size(400, 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
