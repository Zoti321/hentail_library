import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../support/pump_design_system_app.dart';

void _expectAlpha(Color? color, double expected) {
  expect(color, isNotNull);
  expect(color!.a, closeTo(expected, 0.001));
}

BoxDecoration _firstBoxDecoration(WidgetTester tester, Finder scope) {
  final Iterable<DecoratedBox> boxes = tester.widgetList<DecoratedBox>(
    find.descendant(of: scope, matching: find.byType(DecoratedBox)),
  );
  return boxes.first.decoration as BoxDecoration;
}

Future<void> _hoverAt(WidgetTester tester, Offset location) async {
  final TestGesture gesture = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
  );
  await gesture.addPointer(location: location);
  addTearDown(gesture.removePointer);
  await tester.pump();
  await gesture.moveTo(location);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'segmented actions keep touch targets and enlarged text readable',
    (tester) async {
      await pumpDesignSystemApp(
        tester,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Center(
              child: ExpressiveSegmentedBar(
                segments: const [
                  ExpressiveSegmentedSegment(label: 'Comics'),
                  ExpressiveSegmentedSegment(label: 'Series'),
                ],
                selectedIndex: 0,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(ExpressiveSegmentedBar)).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('segmented bar hover/press use M3E state opacities', (
    WidgetTester tester,
  ) async {
    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: Center(
          child: ExpressiveSegmentedBar(
            segments: const <ExpressiveSegmentedSegment>[
              ExpressiveSegmentedSegment(label: 'A'),
              ExpressiveSegmentedSegment(label: 'B'),
            ],
            selectedIndex: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );

    final Finder segmentB = find.text('B');
    final Offset center = tester.getCenter(segmentB);

    await _hoverAt(tester, center);
    final Finder tappable = find.ancestor(
      of: segmentB,
      matching: find.byType(M3ETappable),
    );
    expect(tappable, findsOneWidget);
    _expectAlpha(
      _firstBoxDecoration(tester, tappable).color,
      M3EStateOpacity.hover,
    );

    final TestGesture press = await tester.startGesture(center);
    await tester.pump();
    _expectAlpha(
      _firstBoxDecoration(tester, tappable).color,
      M3EStateOpacity.pressed,
    );
    await press.up();
    await tester.pumpAndSettle();
  });

  testWidgets('nav destination hover/press use M3E state opacities', (
    WidgetTester tester,
  ) async {
    await pumpDesignSystemApp(
      tester,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 240,
            child: ExpressiveNavDestination(
              label: 'Dest',
              selected: false,
              onTap: () {},
            ),
          ),
        ),
      ),
    );

    final Finder dest = find.byType(ExpressiveNavDestination);
    final Offset center = tester.getCenter(dest);

    await _hoverAt(tester, center);
    final Finder overlay = find.descendant(
      of: dest,
      matching: find.byType(ColoredBox),
    );
    expect(overlay, findsWidgets);
    _expectAlpha(
      tester.widgetList<ColoredBox>(overlay).last.color,
      M3EStateOpacity.hover,
    );

    final TestGesture press = await tester.startGesture(center);
    await tester.pump();
    _expectAlpha(
      tester.widgetList<ColoredBox>(overlay).last.color,
      M3EStateOpacity.pressed,
    );
    await press.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'split row keeps press-only radius morph and M3E InkWell overlays',
    (WidgetTester tester) async {
      await pumpDesignSystemApp(
        tester,
        home: SizedBox(
          width: 360,
          height: 200,
          child: SplitListRow(
            onTap: () {},
            child: const SizedBox(height: 56, child: Text('row')),
          ),
        ),
      );

      final Finder row = find.byType(SplitListRow);
      final InkWell ink = tester.widget<InkWell>(
        find.descendant(of: row, matching: find.byType(InkWell)),
      );
      _expectAlpha(
        ink.overlayColor?.resolve(<WidgetState>{WidgetState.hovered}),
        M3EStateOpacity.hover,
      );
      _expectAlpha(
        ink.overlayColor?.resolve(<WidgetState>{WidgetState.pressed}),
        M3EStateOpacity.pressed,
      );

      final BoxDecoration resting = _firstBoxDecoration(tester, row);
      final double restTop = (resting.borderRadius! as BorderRadius).topLeft.x;
      expect(restTop, kSplitListInnerRadius);

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(row),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final BorderRadius mid =
          (_firstBoxDecoration(tester, row).borderRadius! as BorderRadius);
      expect(mid.topLeft.x, greaterThan(kSplitListInnerRadius));
      expect(mid.topLeft.x, lessThan(kTonalSurfaceRadius));

      await gesture.up();
      await tester.pumpAndSettle();
      final BoxDecoration released = _firstBoxDecoration(tester, row);
      expect(
        (released.borderRadius! as BorderRadius).topLeft.x,
        closeTo(kSplitListInnerRadius, 0.01),
      );
    },
  );

  testWidgets('settings tile shell InkWell uses M3E overlay opacities', (
    WidgetTester tester,
  ) async {
    await pumpDesignSystemApp(
      tester,
      home: const Scaffold(
        body: SettingsTileShell(onTap: _noop, child: Text('tile')),
      ),
    );

    final InkWell ink = tester.widget<InkWell>(find.byType(InkWell));
    expect(ink.overlayColor, isNotNull);
    _expectAlpha(
      ink.overlayColor?.resolve(<WidgetState>{WidgetState.hovered}),
      M3EStateOpacity.hover,
    );
    _expectAlpha(
      ink.overlayColor?.resolve(<WidgetState>{WidgetState.pressed}),
      M3EStateOpacity.pressed,
    );
    _expectAlpha(
      ink.overlayColor?.resolve(<WidgetState>{WidgetState.focused}),
      M3EStateOpacity.focus,
    );
  });
}

void _noop() {}
