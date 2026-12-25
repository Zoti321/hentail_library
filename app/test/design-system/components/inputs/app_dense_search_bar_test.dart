import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/design-system/design_system.dart';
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

  testWidgets('long count reflows below search and preserves input on resize', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'alpha');
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    final width = ValueNotifier<double>(240);
    addTearDown(width.dispose);
    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: ValueListenableBuilder<double>(
          valueListenable: width,
          builder: (context, value, _) => Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: value,
              child: AppDenseSearchBar(
                controller: controller,
                focusNode: focus,
                hintText: 'Search',
                matchCountLabel: 'Found 1,234,567 matching comics',
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    focus.requestFocus();
    await tester.pumpAndSettle();
    controller.selection = const TextSelection(baseOffset: 1, extentOffset: 3);
    final fieldRect = tester.getRect(find.byType(M3ESearchBar));
    final countRect = tester.getRect(
      find.text('Found 1,234,567 matching comics'),
    );
    expect(countRect.top, greaterThanOrEqualTo(fieldRect.bottom));
    expect(fieldRect.width, 240);
    expect(tester.takeException(), isNull);
    width.value = 760;
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('Found 1,234,567 matching comics')).top,
      lessThan(tester.getRect(find.byType(M3ESearchBar)).bottom),
    );
    expect(controller.text, 'alpha');
    expect(
      controller.selection,
      const TextSelection(baseOffset: 1, extentOffset: 3),
    );
    expect(focus.hasFocus, isTrue);
  });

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
