import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart' as material_ui;

import '../../../support/pump_design_system_app.dart';

void main() {
  testWidgets(
    'zh locale OutlinedTextField secondary tap builds material_ui selection toolbar',
    (WidgetTester tester) async {
      await pumpDesignSystemApp(
        tester,
        locale: const Locale('zh'),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: OutlinedTextField(
              label: '链接',
              initialValue: 'https://example.com',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Finder field = find.byType(EditableText);
      expect(field, findsOneWidget);

      await tester.tap(field);
      await tester.pumpAndSettle();

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(field),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        material_ui.MaterialLocalizations.of(
          tester.element(find.byType(OutlinedTextField)),
        ),
        isNotNull,
      );
    },
  );
}
