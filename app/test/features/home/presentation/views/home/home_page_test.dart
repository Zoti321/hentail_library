import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/home/presentation/views/home/patterns/home_activity_stats_capsule.dart';
import 'package:hentai_library/features/home/presentation/views/home/home_layout.dart';
import 'package:hentai_library/features/home/presentation/views/home/patterns/home_aggregate_stats_section.dart';
import 'package:hentai_library/features/home/presentation/views/home/patterns/home_page_copy.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_state.dart';
import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_management_section.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_admin_state_providers.dart';
import 'package:hentai_library/features/reading_stats/public.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../../../../widgetbook/preview/md3e_home_page_preview_data.dart';
import '../../../../../support/pump_app.dart';

void main() {
  testWidgets(
    'personal center adapts to available width and keeps navigation',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final double width in <double>[280, 600, 1000]) {
        bool tagsOpened = false;
        await pumpApp(
          tester,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: HomeAggregateStatsSection(
                    counts: HomePagePreviewData.sampleAggregateCounts(),
                    activityStats: const ReadingActivityStats(
                      finishedCount: 12,
                      totalDuration: Duration(hours: 3),
                    ),
                    onOpenTags: () => tagsOpened = true,
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text('个人中心'), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'width: $width');
        final Offset author = tester.getTopLeft(find.text('作者'));
        final Offset parody = tester.getTopLeft(find.text('原作'));
        final Offset character = tester.getTopLeft(find.text('角色'));
        if (width < 360) {
          expect(parody.dy, greaterThan(author.dy));
        } else {
          expect(parody.dy, author.dy);
          expect(
            character.dy,
            width < 760 ? greaterThan(author.dy) : author.dy,
          );
        }
        await tester.ensureVisible(find.text('标签'));
        await tester.tap(find.text('标签'));
        expect(tagsOpened, isTrue);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('shows library management section with preview rows', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 900));
    const LibrarySyncState idleSync = (
      running: false,
      cancelled: false,
      targetLibraryId: null,
      error: null,
      progress: null,
    );
    await pumpApp(
      tester,
      overrides: [librarySyncStateProvider.overrideWithValue(idleSync)],
      home: SizedBox(
        width: 900,
        height: 900,
        child: HomeLayout(
          aggregateCounts: HomePagePreviewData.sampleAggregateCounts(),
          activityStats: const ReadingActivityStats(
            finishedCount: 12,
            totalDuration: Duration(hours: 3, minutes: 20),
          ),
          onOpenMedia: () {},
          libraryManagementSection: HomeLibraryManagementSection(
            libraries: HomePagePreviewData.sampleLibraries(),
            onAddLocalLibrary: () {},
            onAddRemoteLibrary: () {},
          ),
        ),
      ),
    );

    expect(find.text(HomePageCopy.aggregateStatsSectionTitle), findsOneWidget);
    final AppLocalizations l10n = AppLocalizations.of(
      tester.element(find.byType(HomeLayout)),
    );
    expect(find.text(l10n.homeActivityStatsTitle), findsOneWidget);
    expect(find.text(l10n.homeStatFinishedComics), findsOneWidget);
    expect(find.text(l10n.homeStatReadingDuration), findsOneWidget);
    expect(find.text('阅读历史'), findsNothing);
    expect(find.text('回收站'), findsNothing);
    expect(find.text('媒体'), findsOneWidget);
    expect(find.text(l10n.mediaSubtitle), findsOneWidget);
    expect(find.text('进入'), findsNothing);
    expect(find.textContaining('2552'), findsOneWidget);
    expect(find.text('我的漫画库'), findsOneWidget);
    expect(find.text('本机漫画'), findsOneWidget);
    expect(find.text('NAS WebDAV'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  for (final config in [
    (
      name: 'desktop-zh',
      size: const Size(1440, 900),
      scale: 1.0,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
    (
      name: 'compact-en-large-text',
      size: const Size(390, 844),
      scale: 2.0,
      locale: const Locale('en'),
      brightness: Brightness.dark,
    ),
    (
      name: 'narrow-zh',
      size: const Size(280, 844),
      scale: 1.0,
      locale: const Locale('zh'),
      brightness: Brightness.light,
    ),
  ]) {
    testWidgets('reading stats adapt to ${config.name}', (
      WidgetTester tester,
    ) async {
      await tester.binding.setSurfaceSize(config.size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const String captureDirectory = String.fromEnvironment(
        'HOME_ACTIVITY_STATS_CAPTURE_DIRECTORY',
      );
      if (captureDirectory.isNotEmpty) {
        for (final font in [
          (
            family: kAppFontFamily,
            asset: 'assets/fonts/NotoSans-VariableFont_wdth_wght.ttf',
          ),
          (
            family: kAppFontFamilyNotoSansSc,
            asset: 'assets/fonts/NotoSansSC-VariableFont_wght.ttf',
          ),
        ]) {
          await (FontLoader(
            font.family,
          )..addFont(rootBundle.load(font.asset))).load();
        }
      }
      await pumpApp(
        tester,
        locale: config.locale,
        brightness: config.brightness,
        home: M3ETheme(
          data: assembleAppTheme(
            config.brightness,
            font: const AppFontSpec(
              family: kAppFontFamily,
              fallbacks: <String>[kAppFontFamilyNotoSansSc],
            ),
          ).m3e,
          child: Builder(
            builder: (BuildContext context) {
              final AppLocalizations l10n = AppLocalizations.of(context);
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(config.scale)),
                child: Center(
                  child: SizedBox(
                    width: config.size.width - 32,
                    child: RepaintBoundary(
                      key: const ValueKey<String>(
                        'home-activity-stats-capture',
                      ),
                      child: HomeActivityStatsCapsule(
                        title: l10n.homeActivityStatsTitle,
                        leftValue: '13',
                        leftLabel: l10n.homeStatFinishedComics,
                        rightValue: l10n.homeReadingDurationHoursMinutes(3, 20),
                        rightLabel: l10n.homeStatReadingDuration,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('13'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (captureDirectory.isNotEmpty) {
        final RenderRepaintBoundary boundary = tester
            .renderObject<RenderRepaintBoundary>(
              find.byKey(const ValueKey<String>('home-activity-stats-capture')),
            );
        await tester.runAsync(() async {
          final ui.Image image = await boundary.toImage(pixelRatio: 1);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await Directory(captureDirectory).create(recursive: true);
          await File('$captureDirectory/${config.name}.png')
              .writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
    });
  }
}
