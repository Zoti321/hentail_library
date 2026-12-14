import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// flutter drive --profile -d windows --target=integration_test/series_reorder_perf_test.dart --driver=test_driver/history_perf_driver.dart
/// Measures Flutter image cache and frame timings with synthetic PNG covers.
/// No native thumbnail generation, database, or network costs are included.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final binding = IntegrationTestWidgetsFlutterBinding.instance
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('200-item Series grid reorder, cold and warm covers', (
    tester,
  ) async {
    final theme = assembleAppTheme(Brightness.light);
    final png = await _coverPng();
    final covers = List.generate(
      200,
      (_) => MemoryImage(Uint8List.fromList(png)),
    );
    final cache = PaintingBinding.instance.imageCache;
    for (final label in ['cold', 'warm']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      if (label == 'cold') cache.clear();
      final frames = <FrameTiming>[];
      final unique = <int>{};
      final misses = <int>{};
      int builds = 0;
      int writes = 0;
      int ended = 0;
      var ids = List.generate(200, (i) => i);
      void onTimings(List<FrameTiming> batch) => frames.addAll(batch);
      binding.addTimingsCallback(onTimings);
      try {
        await tester.pumpWidget(
          M3ETheme(
            data: theme.m3e,
            child: MaterialApp(
              theme: theme.material,
              localizationsDelegates: materialLocalizationsDelegates,
              home: Scaffold(
                body: StatefulBuilder(
                  builder: (context, setState) {
                    return CustomScrollView(
                      slivers: [
                        ReorderableCatalogGridSliver(
                          itemCount: ids.length,
                          itemKeyOf: (index) => ids[index],
                          itemBuilder: (_, index, _) {
                            builds++;
                            final id = ids[index];
                            unique.add(id);
                            if (!cache.containsKey(covers[id])) {
                              misses.add(id);
                            }
                            return ComicCard(
                              title: 'Volume $id',
                              subtitle: '240 pages',
                              cover: Image(
                                image: covers[id],
                                fit: BoxFit.cover,
                              ),
                            );
                          },
                          onReorder: (from, to) {
                            writes++;
                            setState(() => ids = applyReorder(ids, from, to));
                          },
                          onDragSessionEnded: () => ended++,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (int i = 0; i < 4; i++) {
          final start = tester.getCenter(
            find.byKey(ValueKey<Object>(ids.first)),
          );
          final target = tester.getCenter(find.byKey(ValueKey<Object>(ids[3])));
          final gesture = await tester.startGesture(start);
          await tester.pump(const Duration(milliseconds: 550));
          for (int step = 1; step <= 24; step++) {
            await gesture.moveTo(Offset.lerp(start, target, step / 24)!);
            await tester.pump(const Duration(milliseconds: 16));
          }
          if (i.isEven) {
            await gesture.up();
          } else {
            await gesture.cancel();
          }
          await tester.pumpAndSettle();
        }
        // The engine batches frame timings in profile builds.
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      } finally {
        binding.removeTimingsCallback(onTimings);
      }
      expect(frames, isNotEmpty);
      expect(ended, 4);
      expect(find.byType(ReorderableCatalogDragProxyScope), findsNothing);
      expect(binding.transientCallbackCount, 0);
      expect(writes, 2);
      String stats(Duration Function(FrameTiming) duration) {
        final us =
            frames.map((frame) => duration(frame).inMicroseconds).toList()
              ..sort();
        final avg = us.reduce((a, b) => a + b) / us.length / 1000;
        final p95 = us[((us.length - 1) * .95).round()] / 1000;
        return '${avg.toStringAsFixed(2)}/${p95.toStringAsFixed(2)}ms';
      }

      debugPrint(
        '[PERF] $label frames=${frames.length} build(avg/p95)=${stats((f) => f.buildDuration)} raster(avg/p95)=${stats((f) => f.rasterDuration)} cards=$builds distinct=${unique.length} uncached=${misses.length} writes=$writes',
      );
    }
  });
}

Future<Uint8List> _coverPng() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const rect = Rect.fromLTWH(0, 0, 240, 360);
  canvas.drawRect(
    rect,
    Paint()
      ..shader = const LinearGradient(
        colors: [Colors.blue, Colors.amber],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(rect),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(240, 360);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}
