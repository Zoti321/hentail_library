import 'package:eromi/design-system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_design_system_app.dart';

void main() {
  for (final platform in <TargetPlatform>[
    TargetPlatform.windows,
    TargetPlatform.macOS,
  ]) {
    testWidgets(
      'find focuses the existing field on $platform and respects composition',
      (tester) async {
        final search = FocusNode();
        final editor = FocusNode();
        final controller = TextEditingController(text: 'existing query');
        final composing = TextEditingController(text: 'input');
        addTearDown(search.dispose);
        addTearDown(editor.dispose);
        addTearDown(controller.dispose);
        addTearDown(composing.dispose);
        await pumpDesignSystemApp(
          tester,
          home: Scaffold(
            body: PageSearchShortcut(
              focusNode: search,
              child: Column(
                children: <Widget>[
                  TextField(focusNode: search, controller: controller),
                  TextField(focusNode: editor, controller: composing),
                ],
              ),
            ),
          ),
        );
        final modifier = platform == TargetPlatform.macOS
            ? LogicalKeyboardKey.metaLeft
            : LogicalKeyboardKey.controlLeft;
        Future<void> findCommand() async {
          await tester.sendKeyDownEvent(modifier);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
          await tester.sendKeyUpEvent(modifier);
          await tester.pump();
        }

        await findCommand();
        expect(search.hasFocus, isTrue);
        expect(controller.text, 'existing query');
        editor.requestFocus();
        await tester.pump();
        composing.value = const TextEditingValue(
          text: 'input',
          selection: TextSelection.collapsed(offset: 5),
          composing: TextRange(start: 0, end: 5),
        );
        await findCommand();
        expect(editor.hasFocus, isTrue);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets('modal route keeps its focus instead of underlying page search', (
    tester,
  ) async {
    final search = FocusNode();
    addTearDown(search.dispose);
    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: Builder(
          builder: (context) => PageSearchShortcut(
            focusNode: search,
            child: Column(
              children: <Widget>[
                TextField(focusNode: search),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        const AlertDialog(content: TextField(autofocus: true)),
                  ),
                  child: const Text('Open modal'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open modal'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(search.hasFocus, isFalse);
    expect(find.byType(AlertDialog), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
