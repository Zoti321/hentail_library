import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../support/pump_design_system_app.dart';
import '../../../support/test_view.dart';

Widget _content({String message = 'Saved'}) => Builder(
  builder: (context) => TextButton(
    onPressed: () => showAppSnackbar(context, message: message),
    child: const Text('Show'),
  ),
);

Future<void> _show(WidgetTester tester) async {
  await tester.tap(find.text('Show'));
  await tester.pumpAndSettle();
}

void main() {
  for (final double width in <double>[390, 839, 840, 1440, 1920]) {
    testWidgets('Snackbar placement at window width $width', (tester) async {
      configureTestView(tester, Size(width, 768));
      await pumpDesignSystemApp(
        tester,
        home: ShellContentLayout(pane: _content()),
      );
      await _show(tester);
      final Rect bar = tester.getRect(find.byType(M3ESnackbar));
      if (width >= 840) {
        expect(bar.left, kAppSnackbarInset);
        expect(bar.width, lessThan(kAppSnackbarMaxWidth));
      } else {
        expect(bar.center.dx, closeTo(width / 2, 0.1));
      }
      expect(bar.bottom, 768 - kAppSnackbarInset);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('long messages cap width and adapt while visible', (
    tester,
  ) async {
    configureTestView(tester, const Size(1024, 768));
    await pumpDesignSystemApp(
      tester,
      home: ShellContentLayout(
        pane: _content(message: List.filled(20, 'Long message ').join()),
      ),
    );
    await _show(tester);
    expect(
      tester.getSize(find.byType(M3ESnackbar)).width,
      kAppSnackbarMaxWidth,
    );
    tester.view.physicalSize = const Size(390, 768);
    await tester.pumpAndSettle();
    final Rect bar = tester.getRect(find.byType(M3ESnackbar));
    expect(bar.left, kAppSnackbarInset);
    expect(bar.right, 390 - kAppSnackbarInset);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom navigation stays below Snackbar', (tester) async {
    await pumpDesignSystemApp(
      tester,
      home: ShellContentLayout(
        pane: _content(),
        bottomNavigation: const SizedBox(height: 80, child: Text('Navigation')),
      ),
    );
    await _show(tester);
    final Rect bar = tester.getRect(find.byType(M3ESnackbar));
    final Rect navigation = tester.getRect(find.text('Navigation'));
    expect(bar.bottom, lessThanOrEqualTo(navigation.top - kAppSnackbarInset));
  });

  testWidgets('new feedback replaces previous message and auto-dismisses', (
    tester,
  ) async {
    await pumpDesignSystemApp(
      tester,
      home: ShellContentLayout(pane: _content()),
    );
    await _show(tester);
    final BuildContext context = tester.element(find.text('Show'));
    showAppSnackbar(context, message: 'Updated');
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    expect(find.text('Updated'), findsOneWidget);
    expect(find.byType(M3ESnackbar), findsOneWidget);
    await tester.pump(kAppSnackbarDefaultDuration);
    await tester.pumpAndSettle();
    expect(find.byType(M3ESnackbar), findsNothing);
  });

  testWidgets('large text is included in content width', (tester) async {
    configureTestView(tester, const Size(1024, 768));
    await pumpDesignSystemApp(
      tester,
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(1024, 768),
          textScaler: TextScaler.linear(2),
        ),
        child: ShellContentLayout(pane: _content()),
      ),
    );
    await _show(tester);
    final Finder message = find.text('Saved');
    final Rect bar = tester.getRect(find.byType(M3ESnackbar));
    expect(bar.contains(tester.getTopLeft(message)), isTrue);
    expect(bar.contains(tester.getBottomRight(message)), isTrue);
    expect(bar.width, lessThanOrEqualTo(kAppSnackbarMaxWidth));
    expect(tester.takeException(), isNull);
  });
}
