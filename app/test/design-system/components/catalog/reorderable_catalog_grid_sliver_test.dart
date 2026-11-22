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
            onDragSessionEnded: onDragSessionEnded,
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

      await _longPressDrag(
        tester,
        find.text('A'),
        delta: const Offset(180, 0),
      );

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

      await _longPressDrag(
        tester,
        find.text('A'),
        delta: const Offset(200, 0),
      );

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
                onReorder: (_, __) {},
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
  const _TrackedCover({super.key, required this.id});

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
