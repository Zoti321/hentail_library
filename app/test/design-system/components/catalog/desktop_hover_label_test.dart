import 'dart:ui';

import 'package:eromi/design-system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/pump_design_system_app.dart';

void main() {
  testWidgets(
    'detail titles explain only actual overflow and remain selectable',
    (tester) async {
      final width = ValueNotifier<double>(400);
      addTearDown(width.dispose);
      await pumpDesignSystemApp(
        tester,
        home: Scaffold(
          body: Center(
            child: ValueListenableBuilder<double>(
              valueListenable: width,
              builder: (_, value, child) =>
                  SizedBox(width: value, child: child),
              child: const ComicDetailTitle(title: 'Short title'),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(SelectableText)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Short title'), findsOneWidget);
      width.value = 40;
      await tester.pump();
      await mouse.moveTo(Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(SelectableText)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Short title'), findsNWidgets(2));
      width.value = 400;
      await tester.pumpAndSettle();
      expect(find.text('Short title'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'waits one second, stays fixed and permits reading in the label',
    (tester) async {
      await pumpDesignSystemApp(
        tester,
        home: const Scaffold(
          body: Center(
            child: DesktopHoverLabel(
              message: 'Read this explanation',
              child: SizedBox(width: 160, height: 48),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(find.byType(DesktopHoverLabel)));
      await tester.pump(const Duration(milliseconds: 999));
      expect(find.text('Read this explanation'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Read this explanation'), findsOneWidget);
      final original = tester.getRect(find.text('Read this explanation'));
      await mouse.moveTo(original.center);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Read this explanation'), findsOneWidget);
      expect(tester.getRect(find.text('Read this explanation')), original);
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Read this explanation'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('keyboard focus waits and Escape dismisses only the label', (
    tester,
  ) async {
    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: Center(
          child: DesktopHoverLabel(
            message: 'Keyboard action',
            child: IconButton(icon: const Icon(Icons.add), onPressed: () {}),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 999));
    expect(find.text('Keyboard action'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Keyboard action'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Keyboard action'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Keyboard action'), findsNothing);
    expect(find.byType(IconButton), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'changing targets resets the wait and only one explanation is visible',
    (tester) async {
      await pumpDesignSystemApp(
        tester,
        home: Scaffold(
          body: Row(
            children: <Widget>[
              DesktopHoverLabel(
                message: 'First action',
                child: IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {},
                ),
              ),
              DesktopHoverLabel(
                message: 'Second action',
                child: IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: () {},
                ),
              ),
            ],
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(700, 500));
      await mouse.moveTo(tester.getCenter(find.byIcon(Icons.add)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('First action'), findsOneWidget);
      await mouse.moveTo(tester.getCenter(find.byIcon(Icons.remove)));
      await tester.pump(const Duration(milliseconds: 999));
      expect(find.text('First action'), findsNothing);
      expect(find.text('Second action'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Second action'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Second action'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('Escape closes an explanation before its dialog', (tester) async {
    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => AlertDialog(
                content: DesktopHoverLabel(
                  message: 'Dialog action',
                  child: IconButton(
                    autofocus: true,
                    onPressed: () {},
                    icon: const Icon(Icons.add),
                  ),
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byIcon(Icons.add)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Dialog action'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Dialog action'), findsNothing);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
