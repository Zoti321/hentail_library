import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../support/pump_design_system_app.dart';

void main() {
  testWidgets('English view actions expose localized names', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDesignSystemApp(
      tester,
      locale: const Locale('en'),
      home: Center(
        child: CatalogViewModeButtonGroup(
          mode: CatalogViewMode.grid,
          onModeChanged: (_) {},
        ),
      ),
    );
    expect(find.bySemanticsLabel('Grid view'), findsOneWidget);
    expect(find.bySemanticsLabel('List view'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('toggles between grid and list modes', (
    WidgetTester tester,
  ) async {
    CatalogViewMode mode = CatalogViewMode.grid;

    await pumpDesignSystemApp(
      tester,
      home: Center(
        child: CatalogViewModeButtonGroup(
          mode: mode,
          onModeChanged: (CatalogViewMode value) => mode = value,
        ),
      ),
    );

    expect(find.byType(M3EButtonGroup), findsOneWidget);
    expect(CatalogViewModeButtonGroup.indexForMode(mode), 0);

    await tester.tap(find.bySemanticsLabel('列表视图'));
    await tester.pumpAndSettle();

    expect(mode, CatalogViewMode.list);
    expect(CatalogViewModeButtonGroup.indexForMode(mode), 1);
  });
}
