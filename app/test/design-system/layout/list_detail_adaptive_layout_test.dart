import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';

import '../../support/pump_design_system_app.dart';

void main() {
  testWidgets('pane boundary uses parent width and survives resizing', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final width in <double>[839, 840, 1600, 390, 840]) {
      await pumpDesignSystemApp(
        tester,
        home: Center(
          child: SizedBox(
            width: width,
            height: 400,
            child: ListDetailAdaptiveLayout(
              listPane: const Text('list'),
              detailPane: const Text('detail'),
            ),
          ),
        ),
      );
      expect(find.text('list'), findsOneWidget);
      expect(
        find.text('detail'),
        width >= 840 ? findsOneWidget : findsNothing,
        reason: 'parent=$width, window=1600',
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('compact detail selection returns to two panes when expanded', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final width in <double>[390, 840, 700]) {
      await pumpDesignSystemApp(
        tester,
        home: Center(
          child: SizedBox(
            width: width,
            height: 400,
            child: ListDetailAdaptiveLayout(
              showDetailOnCompact: true,
              listPane: const Text('list'),
              detailPane: const Text('detail'),
            ),
          ),
        ),
      );
      expect(find.text('detail'), findsOneWidget);
      expect(find.text('list'), width >= 840 ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('expanded width shows list and detail panes', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    await pumpDesignSystemApp(
      tester,
      home: Center(
        child: SizedBox(
          width: 1280,
          height: 400,
          child: ListDetailAdaptiveLayout(
            listPaneKey: const Key('_list'),
            detailPaneKey: const Key('_detail'),
            listPane: const Text('list'),
            detailPane: const Text('detail'),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('_list')), findsOneWidget);
    expect(find.byKey(const Key('_detail')), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('compact width shows list only by default', (
    WidgetTester tester,
  ) async {
    await pumpDesignSystemApp(
      tester,
      home: Center(
        child: SizedBox(
          width: 390,
          height: 400,
          child: ListDetailAdaptiveLayout(
            listPaneKey: const Key('_list'),
            detailPaneKey: const Key('_detail'),
            listPane: const Text('list'),
            detailPane: const Text('detail'),
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('_list')), findsOneWidget);
    expect(find.byKey(const Key('_detail')), findsNothing);
    await tester.binding.setSurfaceSize(null);
  });
}
