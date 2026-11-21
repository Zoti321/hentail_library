import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/reader/presentation/patterns/reader/reader_chrome_overlay.dart';
import 'package:hentai_library/features/reader/presentation/patterns/reader/reader_top_bar.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../../../support/pump_app.dart';

/// Regression: docked M3EAppBar.top used to setState during SPL layout via
/// Scaffold's ScrollNotificationObserver.
void main() {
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
                  return SizedBox(
                    height: 120,
                    child: Text('page-$index'),
                  );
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
