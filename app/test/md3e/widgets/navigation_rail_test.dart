import 'package:eromi/shared/ui/shell/shell_navigation.dart'
    show defaultNavigationRailDestinations;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';

import '../../../widgetbook/lab/theme/md3e_theme.dart';

import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../support/pump_app.dart';

void main() {
  testWidgets('controller keeps expanding, collapsing and selecting the rail', (
    tester,
  ) async {
    final controller = M3ENavigationRailController();
    final selected = <int>[];
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      home: ExpressiveNavigationRail(
        destinations: const <ExpressiveNavigationRailDestination>[
          ExpressiveNavigationRailDestination(label: 'Home', icon: Icons.home),
          ExpressiveNavigationRailDestination(
            label: 'History',
            icon: Icons.history,
          ),
        ],
        selectedIndex: 0,
        extended: false,
        controller: controller,
        onDestinationSelected: selected.add,
      ),
    );
    await tester.pumpAndSettle();
    controller.expand();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.menu_open), findsOneWidget);
    expect(controller.expanded, isTrue);
    controller.collapse();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(controller.expanded, isFalse);
    controller.select(1);
    expect(selected, <int>[1]);
  });

  testWidgets('arrow navigation includes the menu before the destinations', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: ExpressiveNavigationRail(
        destinations: const <ExpressiveNavigationRailDestination>[
          ExpressiveNavigationRailDestination(label: 'Home', icon: Icons.home),
          ExpressiveNavigationRailDestination(
            label: 'History',
            icon: Icons.history,
          ),
        ],
        selectedIndex: 0,
        extended: false,
        onDestinationSelected: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    final menu = tester.widget<AppIconButton>(find.byType(AppIconButton));
    menu.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(menu.focusNode!.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(menu.focusNode!.hasFocus, isTrue);
  });

  testWidgets('immersive rail retains a reachable collapsed menu', (
    tester,
  ) async {
    final controller = M3ENavigationRailController();
    addTearDown(controller.dispose);
    await pumpApp(
      tester,
      home: ExpressiveNavigationRail(
        destinations: const <ExpressiveNavigationRailDestination>[
          ExpressiveNavigationRailDestination(label: 'Home', icon: Icons.home),
        ],
        selectedIndex: 0,
        extended: false,
        hideWhenCollapsed: true,
        controller: controller,
        onDestinationSelected: (_) {},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.menu), findsOneWidget);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(controller.expanded, isTrue);
    expect(find.byIcon(Icons.menu_open), findsOneWidget);
    controller.hide();
    await tester.pumpAndSettle();
    expect(controller.expanded, isFalse);
    expect(find.byIcon(Icons.menu), findsOneWidget);
  });

  testWidgets('ExpressiveNavigationRail selects destination and toggles menu', (
    WidgetTester tester,
  ) async {
    var selected = 0;
    var extended = false;

    await pumpApp(
      tester,
      home: StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) {
          return ExpressiveNavigationRail(
            destinations: defaultNavigationRailDestinations(context.l10n),
            selectedIndex: selected,
            extended: extended,
            onDestinationSelected: (int index) =>
                setState(() => selected = index),
            onMenuPressed: () => setState(() => extended = !extended),
          );
        },
      ),
    );

    expect(find.text('漫画库'), findsOneWidget);
    await tester.tap(find.text('漫画库'));
    await tester.pump();
    expect(selected, 1);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(extended, isTrue);
    expect(find.byIcon(Icons.menu_open), findsOneWidget);
  });

  testWidgets('collapsed rail uses MASTER shell widths in M3E theme', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      home: Builder(
        builder: (BuildContext context) {
          return ExpressiveNavigationRail(
            destinations: defaultNavigationRailDestinations(context.l10n),
            selectedIndex: 0,
            extended: false,
            onDestinationSelected: (_) {},
          );
        },
      ),
    );

    final M3ENavigationRailTheme theme = M3ETheme.of(
      tester.element(find.byType(M3ENavigationRail)),
    ).navigationRailTheme;
    expect(
      theme.collapsedWidth,
      ExpressiveNavigationRailMetrics.collapsedWidth,
    );
    expect(
      theme.expandedMinWidth,
      ExpressiveNavigationRailMetrics.expandedWidth,
    );
    expect(theme.itemVerticalGap, 8);
  });

  testWidgets('rail chrome uses surfaceContainerLow from lab theme', (
    WidgetTester tester,
  ) async {
    final M3EThemeData m3e = buildThemeData();

    await pumpApp(
      tester,
      home: Builder(
        builder: (BuildContext context) {
          return ExpressiveNavigationRail(
            destinations: defaultNavigationRailDestinations(context.l10n),
            selectedIndex: 0,
            extended: false,
            onDestinationSelected: (_) {},
          );
        },
      ),
    );

    final M3ENavigationRailTheme theme = M3ETheme.of(
      tester.element(find.byType(M3ENavigationRail)),
    ).navigationRailTheme;
    expect(theme.containerColor, m3e.colorScheme.surfaceContainerLow);
  });
}
