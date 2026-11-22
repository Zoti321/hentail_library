import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../support/pump_design_system_app.dart';

void main() {
  for (final width in [240.0, double.infinity]) {
    testWidgets('search fits local width $width with result count', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final field = AppDenseSearchBar(
        controller: controller,
        hintText: 'Search',
        matchCountLabel: '100 results',
        onChanged: (_) {},
      );
      await pumpDesignSystemApp(
        tester,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: width.isFinite
                ? SizedBox(width: width, child: field)
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: field,
                  ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(M3ESearchBar)).width,
        lessThanOrEqualTo(width.isFinite ? width : AppDenseSearchBar.maxWidth),
      );
      expect(find.text('100 results'), findsOneWidget);
    });
  }

  testWidgets('notifyOnChange false skips typing but submits and clears', (
    tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    final List<String> changes = <String>[];
    final List<String> submitted = <String>[];

    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: AppDenseSearchBar(
          controller: controller,
          hintText: 'Search',
          notifyOnChange: false,
          onChanged: changes.add,
          onSubmitted: submitted.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText), 'alpha');
    await tester.pump();
    expect(changes, isEmpty);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(submitted, <String>['alpha']);

    await tester.tap(find.byIcon(M3EIcons.close));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(changes, contains(''));
  });
}
