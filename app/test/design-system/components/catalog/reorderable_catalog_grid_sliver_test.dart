import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';

import '../../../support/pump_design_system_app.dart';

Future<void> _pumpGrid(
  WidgetTester tester, {
  required List<String> items,
  required void Function(int oldIndex, int newIndex) onReorder,
  VoidCallback? onEnterReorderMode,
  VoidCallback? onDragSessionEnded,
  bool enabled = true,
  bool reduceMotion = false,
  CatalogGridItemBuilder? itemBuilder,
}) {
  return pumpDesignSystemApp(
    tester,
    home: MediaQuery(
      data: MediaQueryData.fromView(tester.view)
          .copyWith(disableAnimations: reduceMotion),
      child: Scaffold(
        body: CustomScrollView(
          slivers: <Widget>[
            ReorderableCatalogGridSliver(
              itemCount: items.length,
              enabled: enabled,
              onEnterReorderMode: onEnterReorderMode,
              onDragSessionEnded: onDragSessionEnded,
              onReorder: onReorder,
              itemKeyOf: (int index) => items[index],
              itemBuilder:
                  itemBuilder ??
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
    testWidgets('cancel at the edge abandons the drop and releases the grid', (
      WidgetTester tester,
    ) async {
      final List<(int, int)> calls = [];
      var ended = 0;
      await _pumpGrid(
        tester,
        items: List.generate(200, (int i) => 'item-$i'),
        onReorder: (int from, int to) => calls.add((from, to)),
        onDragSessionEnded: () => ended++,
      );
      for (int i = 0; i < 3; i++) {
        final TestGesture drag = await tester.startGesture(
          tester.getCenter(find.text('item-0')),
        );
        await tester.pump(const Duration(milliseconds: 600));
        await drag.moveTo(const Offset(500, 599));
        await tester.pump();
        await drag.cancel();
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
        expect(ended, i + 1);
        expect(find.text('item-0'), findsOneWidget);
        expect(tester.binding.transientCallbackCount, 0);
      }
      await _longPressDrag(
        tester,
        find.text('item-0'),
        delta: const Offset(200, 0),
      );
      expect(calls, [(0, 2)]);
    });

    testWidgets('window resize cancels a drag before release', (tester) async {
      final List<(int, int)> calls = [];
      var ended = 0;
      await _pumpGrid(
        tester,
        items: ['A', 'B', 'C'],
        onReorder: (int from, int to) => calls.add((from, to)),
        onDragSessionEnded: () => ended++,
      );
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(find.text('A')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await drag.moveTo(tester.getCenter(find.text('C')));
      addTearDown(tester.view.resetPhysicalSize);
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();
      expect(ended, 1);
      expect(find.text('A'), findsOneWidget);
      await drag.up();
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(ended, 1);
    });

    testWidgets('reduced motion drops without a settle animation', (
      tester,
    ) async {
      final List<(int, int)> calls = [];
      await _pumpGrid(
        tester,
        items: ['A', 'B', 'C'],
        reduceMotion: true,
        onReorder: (int from, int to) => calls.add((from, to)),
      );
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(find.text('A')),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 600));
      await drag.moveTo(tester.getCenter(find.text('C')) + const Offset(5, 10));
      await drag.up();
      await tester.pump();
      expect(calls, [(0, 3)]);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets(
      'edge scroll reaches offscreen rows without rebuilding each pointer move',
      (tester) async {
        final List<(int, int)> calls = [];
        int builds = 0;
        await _pumpGrid(
          tester,
          items: List.generate(200, (i) => 'item-$i'),
          onReorder: (int from, int to) => calls.add((from, to)),
          itemBuilder: (_, int index, _) {
            builds++;
            return ColoredBox(
              color: Colors.grey,
              child: Center(child: Text('item-$index')),
            );
          },
        );
        expect(find.text('item-20'), findsNothing);
        final TestGesture drag = await tester.startGesture(
          tester.getCenter(find.text('item-0')),
        );
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        final initialBuilds = builds;
        for (int i = 0; i < 10; i++) {
          await drag.moveBy(const Offset(1, 0));
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(
          builds,
          initialBuilds,
          reason: 'moving the proxy should not recreate cover widgets',
        );
        await drag.moveTo(const Offset(100, 598));
        for (int i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        // Drop on the physical slot. The card itself has shifted to make space.
        await drag.moveTo(
          tester.getCenter(find.byKey(const ValueKey<Object>('item-20'))),
        );
        await drag.up();
        await tester.pumpAndSettle();
        expect(calls, [(0, 21)]);
      },
    );

    testWidgets(
      'secondary click, excluded actions and ordinary scrolling stay independent of dragging',
      (tester) async {
        var entries = 0;
        var actions = 0;
        var menus = 0;
        await _pumpGrid(
          tester,
          items: List.generate(40, (i) => 'item-$i'),
          onReorder: (_, _) => fail('unexpected move'),
          onEnterReorderMode: () => entries++,
          itemBuilder: (_, int index, _) => GestureDetector(
            onSecondaryTap: () => menus++,
            child: ColoredBox(
              color: Colors.grey,
              child: Column(
                children: [
                  Text('item-$index'),
                  ReorderExclude(
                    child: TextButton(
                      onPressed: () => actions++,
                      child: Text('action-$index'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        final origin = tester.getCenter(find.text('item-0'));
        final pointer = await tester.startGesture(
          origin,
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryButton,
        );
        await tester.pump(const Duration(milliseconds: 600));
        await pointer.up();
        await tester.pumpAndSettle();
        expect(menus, 1);
        await tester.longPress(find.text('action-0'));
        await tester.pumpAndSettle();
        expect(actions, 1);
        final scroll = await tester.startGesture(
          tester.getCenter(find.text('item-4')),
        );
        await scroll.moveBy(const Offset(0, -60));
        await tester.pump(const Duration(milliseconds: 600));
        await scroll.moveBy(const Offset(0, -40));
        await scroll.up();
        await tester.pumpAndSettle();
        expect(tester.getCenter(find.text('item-0')).dy, lessThan(origin.dy));
        expect(entries, 0);
      },
    );

    testWidgets('authoritative order change aborts an in-flight drop', (
      tester,
    ) async {
      var ended = 0;
      final calls = <(int, int)>[];
      Future<void> show(List<String> items) => _pumpGrid(
        tester,
        items: items,
        onReorder: (from, to) => calls.add((from, to)),
        onDragSessionEnded: () => ended++,
      );
      await show(['A', 'B', 'C']);
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('A')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(
        tester.getCenter(find.text('C')) + const Offset(16, 0),
      );
      await gesture.up();
      await show(['A', 'C', 'B']);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(ended, 1);
      expect(find.text('A'), findsOneWidget);
      expect(
        tester.getCenter(find.text('C')).dx,
        lessThan(tester.getCenter(find.text('B')).dx),
      );
    });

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

      await _longPressDrag(tester, find.text('A'), delta: const Offset(200, 0));

      expect(calls, isNotEmpty);
      final (int from, int to) = calls.single;
      expect(from, 0);
      expect(to, greaterThan(from));
      items
        ..clear()
        ..addAll(applyReorder(<String>['A', 'B', 'C', 'D'], from, to));
      expect(items.first, isNot(equals('A')));
    });

    testWidgets('drag later item to first slot reorders without index glitch', (
      WidgetTester tester,
    ) async {
      final List<String> items = <String>['A', 'B', 'C', 'D'];
      final List<(int, int)> calls = <(int, int)>[];
      await _pumpGrid(
        tester,
        items: items,
        onReorder: (int from, int to) {
          calls.add((from, to));
          final List<String> next = applyReorder(items, from, to);
          items
            ..clear()
            ..addAll(next);
        },
      );

      // Drag D onto A's center; neighbor shifts used to bias content-origin so
      // settle overlapped slot 1 before snapping to slot 0.
      final Offset start = tester.getCenter(find.text('D'));
      final Offset target = tester.getCenter(find.text('A'));
      final TestGesture gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 600));
      final Offset delta = target - start;
      for (int i = 0; i < 12; i++) {
        await gesture.moveBy(delta / 12);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(calls, isNotEmpty);
      final (int from, int to) = calls.single;
      expect(from, 3);
      expect(to, 0);
      expect(items.first, 'D');
      expect(tester.takeException(), isNull);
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

      await _longPressDrag(tester, find.text('A'), delta: const Offset(180, 0));

      expect(entered, isTrue);
      expect(calls, isNotEmpty);
    });

    testWidgets('drop with move calls onDragSessionEnded after onReorder', (
      WidgetTester tester,
    ) async {
      final List<String> events = <String>[];
      await _pumpGrid(
        tester,
        items: <String>['A', 'B', 'C', 'D'],
        onReorder: (int from, int to) => events.add('reorder:$from->$to'),
        onDragSessionEnded: () => events.add('ended'),
      );

      await _longPressDrag(tester, find.text('A'), delta: const Offset(200, 0));

      expect(events, hasLength(2));
      expect(events.first, startsWith('reorder:'));
      expect(events.last, 'ended');
    });

    testWidgets('drop without move still calls onDragSessionEnded', (
      WidgetTester tester,
    ) async {
      var ended = false;
      final List<(int, int)> calls = <(int, int)>[];
      await _pumpGrid(
        tester,
        items: <String>['A', 'B', 'C'],
        onReorder: (int from, int to) => calls.add((from, to)),
        onDragSessionEnded: () => ended = true,
      );

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.text('A')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(calls, isEmpty);
      expect(ended, isTrue);
    });

    testWidgets('drag proxy builds under ReorderableCatalogDragProxyScope', (
      WidgetTester tester,
    ) async {
      final List<bool> proxyFlags = <bool>[];
      await pumpDesignSystemApp(
        tester,
        home: Scaffold(
          body: CustomScrollView(
            slivers: <Widget>[
              ReorderableCatalogGridSliver(
                itemCount: 3,
                onReorder: (_, _) {},
                itemKeyOf: (int index) => index,
                itemBuilder:
                    (
                      BuildContext context,
                      int index,
                      CatalogGridLayout layout,
                    ) {
                      proxyFlags.add(
                        ReorderableCatalogDragProxyScope.maybeOf(context),
                      );
                      return ColoredBox(
                        color: Colors.grey,
                        child: Center(child: Text('item-$index')),
                      );
                    },
              ),
            ],
          ),
        ),
      );

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.text('item-0')),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(proxyFlags.contains(true), isTrue);

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'reorder moves keyed cells without in-place id swap (cover flash)',
      (WidgetTester tester) async {
        _TrackedCover.clear();
        final List<String> items = <String>['A', 'B', 'C', 'D'];

        await pumpDesignSystemApp(
          tester,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                return CustomScrollView(
                  slivers: <Widget>[
                    ReorderableCatalogGridSliver(
                      itemCount: items.length,
                      itemKeyOf: (int index) => items[index],
                      onReorder: (int oldIndex, int newIndex) {
                        setState(() {
                          final List<String> next = applyReorder(
                            items,
                            oldIndex,
                            newIndex,
                          );
                          items
                            ..clear()
                            ..addAll(next);
                        });
                      },
                      itemBuilder:
                          (
                            BuildContext context,
                            int index,
                            CatalogGridLayout layout,
                          ) {
                            // No local key: catch Sliver index-reuse via didUpdateWidget.
                            return _TrackedCover(id: items[index]);
                          },
                    ),
                  ],
                );
              },
            ),
          ),
        );

        await _longPressDrag(
          tester,
          find.text('A'),
          delta: const Offset(200, 0),
        );

        expect(
          _TrackedCover.idSwaps,
          isEmpty,
          reason:
              'SliverChildBuilderDelegate must reparent by key; '
              'in-place id updates flash covers',
        );
        expect(items.first, isNot('A'));
        expect(find.text(items.first), findsOneWidget);
      },
    );
  });
}

/// Records whether the same [State] receives a different item id after rebuild.
class _TrackedCover extends StatefulWidget {
  const _TrackedCover({required this.id});

  final String id;

  static final List<String> idSwaps = <String>[];

  static void clear() => idSwaps.clear();

  @override
  State<_TrackedCover> createState() => _TrackedCoverState();
}

class _TrackedCoverState extends State<_TrackedCover> {
  @override
  void didUpdateWidget(covariant _TrackedCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _TrackedCover.idSwaps.add('${oldWidget.id}->${widget.id}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.grey,
      child: Center(child: Text(widget.id)),
    );
  }
}
