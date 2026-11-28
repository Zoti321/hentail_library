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
  testWidgets('shows pending resources copy', (WidgetTester tester) async {
    final AssembledAppTheme theme = assembleAppTheme(Brightness.light);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          homeScanLibraryCommandProvider.overrideWithValue(
            (context, libraryId) async {},
          ),
          homeLibraryAlertsStreamProvider.overrideWith(
            (ref) => Stream<List<HomeLibraryAlert>>.value(
              const <HomeLibraryAlert>[
                HomeLibraryAlert(
                  libraryId: 'lib-a',
                  displayName: 'Library A',
                  kind: HomeLibraryAlertKind.pendingResourcesDetected,
                  pendingResourceCount: 3,
                  pendingAddedCount: 2,
                  pendingChangedCount: 1,
                ),
              ],
            ),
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
}