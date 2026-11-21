import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';

import '../../../support/pump_design_system_app.dart';

Future<void> _pumpGrid(
  WidgetTester tester, {
  required List<String> items,
  required void Function(int oldIndex, int newIndex) onReorder,
  VoidCallback? onEnterReorderMode,
  bool enabled = true,
}) {
  return pumpDesignSystemApp(
    tester,
    home: Scaffold(
      body: CustomScrollView(
        slivers: <Widget>[
          ReorderableCatalogGridSliver(
            itemCount: items.length,
            enabled: enabled,
            onEnterReorderMode: onEnterReorderMode,
            onReorder: onReorder,
            itemKeyOf: (int index) => items[index],
            itemBuilder:
                (BuildContext context, int index, CatalogGridLayout layout) {
                  return ColoredBox(
                    color: Colors.grey,
                    child: Center(child: Text(items[index])),
                  );
                },
          ),
        ],
      ),
    ),
  );
}

Future<void> _longPressDrag(
  WidgetTester tester,
  Finder start, {
  required Offset delta,
}) async {
  final TestGesture gesture = await tester.startGesture(
    tester.getCenter(start),
  );
  await tester.pump(const Duration(milliseconds: 600));
  for (int i = 0; i < 10; i++) {
    await gesture.moveBy(delta / 10);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  group('ReorderableCatalogGridSliver', () {
    testWidgets('long-press drag reorders with Flutter newIndex convention', (
      WidgetTester tester,
    ) async {
      final List<String> items = <String>['A', 'B', 'C', 'D'];
      final List<(int, int)> calls = <(int, int)>[];
      await _pumpGrid(
        tester,
        items: items,
        onReorder: (int from, int to) => calls.add((from, to)),
      );

      await _longPressDrag(
        tester,
        find.text('A'),
        delta: const Offset(200, 0),
      );

      expect(calls, isNotEmpty);
      final (int from, int to) = calls.single;
      expect(from, 0);
      expect(to, greaterThan(from));
      items
        ..clear()
        ..addAll(applyReorder(<String>['A', 'B', 'C', 'D'], from, to));
      expect(items.first, isNot(equals('A')));
    });

    testWidgets('long-press calls onEnterReorderMode before drag', (
      WidgetTester tester,
    ) async {
      var entered = false;
      final List<(int, int)> calls = <(int, int)>[];
      await _pumpGrid(
        tester,
        items: <String>['A', 'B', 'C'],
        enabled: false,
        onEnterReorderMode: () => entered = true,
        onReorder: (int from, int to) => calls.add((from, to)),
      );

      await _longPressDrag(
        tester,
        find.text('A'),
        delta: const Offset(180, 0),
      );

      expect(entered, isTrue);
      expect(calls, isNotEmpty);
    });
  });
}
