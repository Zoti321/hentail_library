import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/library_browse/presentation/browse/patterns/library/library_catalog_toolbar.dart';
import 'package:eromi/shared/domain/models/enums.dart';

import '../../support/pump_app.dart';

void main() {
  testWidgets(
    'compact enlarged count reflows below reachable catalog actions',
    (tester) async {
      LibraryDisplayTarget? selected;
      await pumpApp(
        tester,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(
            child: SizedBox(
              width: 320,
              child: LibraryCatalogToolbar(
                displayTarget: LibraryDisplayTarget.series,
                comicCount: 10,
                seriesCount: 999999,
                onDisplayTargetChanged: (value) => selected = value,
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getTopLeft(find.text('999999 个系列')).dy,
        greaterThan(tester.getBottomLeft(find.text('系列')).dy),
      );
      await tester.tap(find.text('漫画'));
      expect(selected, LibraryDisplayTarget.comics);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shows series count when display target is series', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      home: Center(
        child: LibraryCatalogToolbar(
          displayTarget: LibraryDisplayTarget.series,
          comicCount: 10,
          seriesCount: 96,
          onDisplayTargetChanged: (_) {},
        ),
      ),
    );

    expect(find.text('96 个系列'), findsOneWidget);
    expect(find.text('10 本'), findsNothing);
  });
}
