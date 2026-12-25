import 'dart:io';
import 'dart:ui' as ui;

import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/presentation/views/comic_detail/comic_detail_page.dart';
import 'package:eromi/features/series/presentation/views/series_detail/series_detail_page_lab_host.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:eromi/features/home/presentation/view_models/home_alert_dismiss_notifier.dart';
import 'package:eromi/features/home/domain/home_alert_dismissal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../widgetbook/hosts/md3e_history_browse_page_lab_host.dart';
import '../../../widgetbook/hosts/md3e_home_page_lab_host.dart';
import '../../../widgetbook/lab/pages/library_browse_page.dart';
import '../../../widgetbook/preview/md3e_comic_detail_page_preview_data.dart';
import '../../../widgetbook/preview/md3e_series_detail_page_preview_data.dart';
import '../../support/pump_app.dart';

void main() {
  for (final config in [
    (
      name: 'desktop-zh-light',
      size: const Size(1440, 1000),
      scale: 1.0,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
    (
      name: 'compact-en-dark-2x',
      size: const Size(390, 844),
      scale: 2.0,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
    (
      name: 'compact-zh-light-2x',
      size: const Size(390, 844),
      scale: 2.0,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
    (
      name: 'desktop-en-dark',
      size: const Size(1440, 1000),
      scale: 1.0,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
  ]) {
    for (final page in ['home', 'library', 'comic', 'series', 'history']) {
      testWidgets('$page remains usable in ${config.name}', (tester) async {
        await tester.binding.setSurfaceSize(config.size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const captureDirectory = String.fromEnvironment(
          'EROMI_HIERARCHY_CAPTURE_DIRECTORY',
        );
        for (final font in [
          (
            family: kAppFontFamily,
            asset: 'assets/fonts/NotoSans-VariableFont_wdth_wght.ttf',
          ),
          (
            family: kAppFontFamilyNotoSansSc,
            asset: 'assets/fonts/NotoSansSC-VariableFont_wght.ttf',
          ),
          (family: 'MaterialIcons', asset: 'fonts/MaterialIcons-Regular.otf'),
          (
            family: 'packages/material_symbols_icons/MaterialSymbolsOutlined',
            asset: 'packages/material_symbols_icons/lib/fonts/MaterialSymbolsOutlined.ttf',
          ),
        ]) {
          await (FontLoader(
            font.family,
          )..addFont(rootBundle.load(font.asset))).load();
        }
        String? openedLibrary;
        LibraryDisplayTarget? selectedTarget;
        var readInvoked = false;
        final Widget content = switch (page) {
          'home' => HomePageLabHost(
            enableReorder: false,
            onLibraryOpen: (id) => openedLibrary = id,
          ),
          'library' => LibraryBrowseLayout(
            displayTarget: LibraryDisplayTarget.comics,
            viewMode: CatalogViewMode.grid,
            filterSortActive: true,
            onDisplayTargetChanged: (value) => selectedTarget = value,
            onFilterSort: () {},
          ),
          'comic' => ComicDetailLayout(
            entry: ComicDetailPagePreviewData.sample(),
            onRead: () => readInvoked = true,
          ),
          'series' => SeriesDetailPageLabHost(
            entry: SeriesDetailPagePreviewData.sample(),
          ),
          _ => HistoryBrowsePageLabHost(clock: DateTime(2026, 6, 15, 14)),
        };
        await pumpApp(
          tester,
          locale: config.locale,
          brightness: config.brightness,
          overrides: [
            homeLibraryAlertsStreamProvider.overrideWith(
              (ref) => Stream.value([]),
            ),
            homeAlertDismissStoreProvider.overrideWith(
              _EmptyHomeAlertDismissStore.new,
            ),
          ],
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(config.scale),
                disableAnimations: true,
              ),
              child: RepaintBoundary(
                key: const ValueKey('capture'),
                child: M3ETheme(
                  data: assembleAppTheme(
                    config.brightness,
                    font: const AppFontSpec(
                      family: kAppFontFamily,
                      fallbacks: [kAppFontFamilyNotoSansSc],
                    ),
                  ).m3e,
                  child: Theme(
                    data: assembleAppTheme(
                      config.brightness,
                      font: const AppFontSpec(
                        family: kAppFontFamily,
                        fallbacks: [kAppFontFamilyNotoSansSc],
                      ),
                    ).material,
                    child: Scaffold(body: content),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (captureDirectory.isNotEmpty) {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('capture')),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await Directory(captureDirectory).create(recursive: true);
            await File('$captureDirectory/$page-${config.name}.png')
                .writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }
        final l10n = AppLocalizations.of(
          tester.element(find.byType(Scaffold).first),
        );
        switch (page) {
          case 'home':
            expect(find.text(l10n.homeOverviewTitle), findsOneWidget);
            await tester.ensureVisible(find.text('本机漫画'));
            await tester.pumpAndSettle();
            await tester.tapAt(tester.getCenter(find.text('本机漫画')));
            expect(openedLibrary, isNotEmpty);
          case 'library':
            await tester.tap(find.text(l10n.libraryTabSeries));
            expect(selectedTarget, LibraryDisplayTarget.series);
          case 'comic':
            await tester.ensureVisible(find.text(l10n.comicDetailRead));
            await tester.pumpAndSettle();
            await tester.tap(find.text(l10n.comicDetailRead));
            expect(readInvoked, isTrue);
          case 'series':
            expect(find.text('葬送的芙莉莲'), findsOneWidget);
          case 'history':
            expect(find.text(l10n.historyTitle), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

class _EmptyHomeAlertDismissStore extends HomeAlertDismissStore {
  @override
  Future<Map<String, HomeAlertDismissEntry>> build() async => {};
}
