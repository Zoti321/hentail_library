import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_chrome_overlay.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_top_bar.dart';
import 'package:eromi/features/reader/presentation/shell/chrome/reader_chrome_scope.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../../support/pump_app.dart';
import '../../../../../support/test_view.dart';

/// Regression: docked M3EAppBar.top used to setState during SPL layout via
/// Scaffold's ScrollNotificationObserver.
void main() {
  for (final truncated in [false, true]) {
    testWidgets(
      'only truncated Reader titles show a hover explanation ($truncated)',
      (tester) async {
        configureTestView(tester, const Size(700, 700));
        final title = truncated
            ? 'A very long Comic title repeated across the entire Reader toolbar and beyond its available width'
            : 'Comic';
        final semantics = tester.ensureSemantics();
        await pumpApp(
          tester,
          home: Scaffold(
            body: ReaderChromeOverlay(
              visible: true,
              topBar: ReaderTopBar(title: title),
              bottomBar: const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(title), findsOneWidget);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: const Offset(0, 400));
        await mouse.moveTo(tester.getCenter(find.text(title)));
        await tester.pump(
          kOverflowTitleHoverWait + const Duration(milliseconds: 50),
        );
        expect(find.text(title), truncated ? findsNWidgets(2) : findsOneWidget);
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        semantics.dispose();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }

  test(
    'chrome text retains AA contrast over both light and dark page imagery',
    () {
      for (final brightness in Brightness.values) {
        for (final seed in [
          kBrandSeedColor,
          colorSchemeSeedForId('teal'),
          const Color(0xFFFF8800),
        ]) {
          final scheme = assembleAppTheme(
            brightness,
            seed: seed,
          ).m3e.colorScheme;
          for (final page in [Colors.white, Colors.black]) {
            final surface = Color.alphaBlend(
              ReaderImmersiveColors.chromeSurface(scheme),
              page,
            );
            for (final foreground in [
              ReaderImmersiveColors.onChrome(scheme),
              ReaderImmersiveColors.onChromeVariant(scheme),
            ]) {
              final a = foreground.computeLuminance();
              final b = surface.computeLuminance();
              final contrast = a > b
                  ? (a + 0.05) / (b + 0.05)
                  : (b + 0.05) / (a + 0.05);
              expect(
                contrast,
                greaterThanOrEqualTo(4.5),
                reason: '$brightness $seed on page $page',
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'compact enlarged title and subtitle retain readable line heights',
    (tester) async {
      configureTestView(tester, const Size(390, 844));
      await pumpApp(
        tester,
        locale: const Locale('en'),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: ReaderChromeOverlay(
              visible: true,
              topBar: ReaderTopBar(
                title: 'Comic title',
                subtitle: 'Series title',
                onBack: () {},
                onOpenSettings: () {},
                onOpenSeriesCatalog: () {},
              ),
              bottomBar: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = tester.getRect(find.text('Comic title'));
      final subtitle = tester.getRect(find.text('Series title'));
      expect(title.bottom, lessThanOrEqualTo(subtitle.top));
      expect(title.top, greaterThanOrEqualTo(0));
      expect(
        find.bySemanticsLabel('Reading settings').hitTestable(),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ReaderTopBar survives ScrollablePositionedList layout under Scaffold',
    (WidgetTester tester) async {
      final ItemScrollController itemScrollController = ItemScrollController();
      final ItemPositionsListener itemPositionsListener =
          ItemPositionsListener.create();

      await pumpApp(
        tester,
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ScrollablePositionedList.builder(
                itemCount: 40,
                itemScrollController: itemScrollController,
                itemPositionsListener: itemPositionsListener,
                itemBuilder: (BuildContext context, int index) {
                  return SizedBox(height: 120, child: Text('page-$index'));
                },
              ),
              const ReaderChromeOverlay(
                visible: true,
                topBar: ReaderTopBar(title: 'Comic', subtitle: 'Series'),
                bottomBar: SizedBox(height: 48, child: Text('bottom')),
              ),
            ],
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Comic'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Force content-dimension / ballistic churn that used to notify the
      // docked app bar during layout.
      itemScrollController.jumpTo(index: 12);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(Scrollable), const Offset(0, -400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    },
  );
}
