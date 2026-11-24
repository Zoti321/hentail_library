import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/ui/shell/shell_navigation.dart';

import '../../../support/pump_design_system_app.dart';

void main() {
  testWidgets(
    'negative selectedIndex leaves every destination unselected',
    (WidgetTester tester) async {
      await pumpDesignSystemApp(
        tester,
        home: Scaffold(
          bottomNavigationBar: ExpressiveNavigationBar(
            destinations: const <ExpressiveNavigationRailDestination>[
              ExpressiveNavigationRailDestination(
                label: '首页',
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
              ),
              ExpressiveNavigationRailDestination(
                label: '漫画库',
                icon: Icons.menu_book_outlined,
                selectedIcon: Icons.menu_book,
              ),
            ],
            selectedIndex: ShellNavigation.noDestinationIndex,
            onDestinationSelected: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Iterable<NavigationRailIcon> icons = tester
          .widgetList<NavigationRailIcon>(find.byType(NavigationRailIcon));
      expect(icons, isNotEmpty);
      expect(icons.every((NavigationRailIcon icon) => !icon.selected), isTrue);
    },
  );
}
