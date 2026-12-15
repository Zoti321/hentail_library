import 'package:shared_preferences/shared_preferences.dart';
import 'package:hentai_library/features/home/infrastructure/repositories/home_alert_dismiss_repository_impl.dart';
import 'package:hentai_library/features/home/presentation/providers/home_alert_dismiss_repository_provider.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/presentation/providers/home_scan_library_command_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:hentai_library/features/home/presentation/views/home/patterns/home_library_alerts.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('only the active alert shows sync and blocked taps explain why', (
    tester,
  ) async {
    final theme = assembleAppTheme(Brightness.light);
    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeAlertDismissRepositoryProvider.overrideWithValue(
            const HomeAlertDismissRepositoryImpl(),
          ),
          homeScanLibraryCommandProvider.overrideWithValue((context, id) async {
            calls++;
          }),
          homeAlertSyncStatusProvider.overrideWithValue(
            (id) => switch (id) {
              'a' => HomeLibrarySyncStatus.syncing,
              'b' => HomeLibrarySyncStatus.queued,
              _ => HomeLibrarySyncStatus.blocked,
            },
          ),
          homeLibraryAlertsStreamProvider.overrideWith(
            (ref) => Stream.value([
              for (final id in ['a', 'b', 'c'])
                HomeLibraryAlert(
                  libraryId: id,
                  displayName: id,
                  kind: HomeLibraryAlertKind.staleSync,
                ),
            ]),
          ),
        ],
        child: M3ETheme(
          data: theme.m3e,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: theme.material,
            home: const Scaffold(body: HomeLibraryAlertStack()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('同步中…'), findsOneWidget);
    expect(find.text('排队等待同步'), findsOneWidget);
    await tester.tap(find.text('扫描漫画库'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('其他库正在同步，请稍后再试'), findsOneWidget);
    expect(calls, 0);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('shows pending resources copy', (WidgetTester tester) async {
    final AssembledAppTheme theme = assembleAppTheme(Brightness.light);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeAlertDismissRepositoryProvider.overrideWithValue(
            const HomeAlertDismissRepositoryImpl(),
          ),
          homeAlertSyncStatusProvider.overrideWithValue(
            (_) => HomeLibrarySyncStatus.idle,
          ),
          homeScanLibraryCommandProvider.overrideWithValue(
            (context, libraryId) async {},
          ),
          homeLibraryAlertsStreamProvider.overrideWith(
            (ref) =>
                Stream<List<HomeLibraryAlert>>.value(const <HomeLibraryAlert>[
                  HomeLibraryAlert(
                    libraryId: 'lib-a',
                    displayName: 'Library A',
                    kind: HomeLibraryAlertKind.pendingResourcesDetected,
                    pendingResourceCount: 3,
                    pendingAddedCount: 2,
                    pendingChangedCount: 1,
                  ),
                ]),
          ),
        ],
        child: M3ETheme(
          data: theme.m3e,
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: theme.material,
            home: const Scaffold(body: HomeLibraryAlertStack()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Library A'), findsOneWidget);
    expect(find.textContaining('2'), findsWidgets);
  });

  testWidgets('orders dismiss before confirm and uses tonal container', (
    WidgetTester tester,
  ) async {
    final AssembledAppTheme theme = assembleAppTheme(Brightness.light);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeAlertDismissRepositoryProvider.overrideWithValue(
            const HomeAlertDismissRepositoryImpl(),
          ),
          homeAlertSyncStatusProvider.overrideWithValue(
            (_) => HomeLibrarySyncStatus.idle,
          ),
          homeScanLibraryCommandProvider.overrideWithValue(
            (context, libraryId) async {},
          ),
          homeLibraryAlertsStreamProvider.overrideWith(
            (ref) =>
                Stream<List<HomeLibraryAlert>>.value(const <HomeLibraryAlert>[
                  HomeLibraryAlert(
                    libraryId: 'lib-a',
                    displayName: '本子',
                    kind: HomeLibraryAlertKind.staleSync,
                    staleDays: 9,
                  ),
                ]),
          ),
        ],
        child: M3ETheme(
          data: theme.m3e,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: theme.material,
            home: const Scaffold(body: HomeLibraryAlertStack()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder later = find.text('隐藏此提醒');
    final Finder scan = find.text('扫描漫画库');
    expect(later, findsOneWidget);
    expect(scan, findsOneWidget);

    final double laterX = tester.getTopLeft(later).dx;
    final double scanX = tester.getTopLeft(scan).dx;
    expect(laterX < scanX, isTrue);

    final Iterable<Material> materials = tester.widgetList<Material>(
      find.descendant(
        of: find.byType(HomeLibraryAlertStack),
        matching: find.byType(Material),
      ),
    );
    expect(
      materials.any(
        (Material m) => m.color == theme.m3e.colorScheme.tertiaryContainer,
      ),
      isTrue,
    );
  });
}
