import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';

/// Real OCR geometry at the engine observation boundary; no fabricated regions.
/// Explicit opt-in avoids downloading models during ordinary integration runs.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('OCR_GEOMETRY');
  const modelRoot = String.fromEnvironment('OCR_MODEL_ROOT');
  testWidgets(
    'real date regions map to ink in original page coordinates',
    (tester) async {
      final engine = OfflineOcrEngine(
        modelRoot: modelRoot.isEmpty ? null : Directory(modelRoot),
      );
      addTearDown(engine.dispose);
      await tester.runAsync(() async {
        if (modelRoot.isEmpty) await engine.prepare();
        expect(jsonDecode(await engine.availabilityJson()), contains('Ready'));
        final page = img.Image(width: 1200, height: 1600);
        img.fill(page, color: img.ColorRgb8(255, 255, 255));
        img.drawString(
          page,
          'First published 2024-06-15',
          font: img.arial48,
          x: 180,
          y: 610,
          color: img.ColorRgb8(0, 0, 0),
        );
        // The large Page exceeds the production 16 MP decode threshold, causing
        // native raster downsampling before recognition. All assertions refer to
        // the original source pixels, not the reduced recognition input.
        for (final name in ['offcenter', 'rotated90', 'large']) {
          final source = switch (name) {
            'rotated90' => img.copyRotate(page, angle: 90),
            'large' => img.copyResize(page, width: 3600, height: 4800),
            _ => page,
          };
          final ink = _inkBounds(source);
          final bytes = img.encodePng(source);
          final identity = {
            'task_id': 'synthetic-geometry',
            'attempt_id': name,
            'comic_id': 'synthetic-page',
            'source_revision': 'geometry-v1',
            'page': {'ordinal': 7, 'location': '$name.png'},
            'image_sha256': sha256.convert(bytes).toString(),
          };
          final response = jsonDecode(
            await engine.recognize(jsonEncode(identity), bytes),
          ) as Map<String, dynamic>;
          expect(response, contains('Recognized'), reason: name);
          final observation = response['Recognized'] as Map<String, dynamic>;
          expect(observation['identity'], identity, reason: name);
          final width = observation['input_width'] as int;
          final height = observation['input_height'] as int;
          final transform =
              observation['input_to_page'] as Map<String, dynamic>;
          expect((transform['a'] as num) * width, closeTo(source.width, .01));
          expect((transform['d'] as num) * height, closeTo(source.height, .01));
          expect(transform['b'], 0);
          expect(transform['c'], 0);
          expect(transform['tx'], 0);
          expect(transform['ty'], 0);
          if (name == 'large') {
            expect(width * height, lessThan(16000000));
            expect(transform['a'] as num, greaterThan(1));
          } else {
            expect(width, source.width);
            expect(height, source.height);
          }
          final dateBlocks = (observation['blocks'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .where((block) => (block['raw_text'] as String).contains('2024'))
              .toList();
          expect(
            dateBlocks,
            isNotEmpty,
            reason: '$name must actually read date',
          );
          for (final block in dateBlocks) {
            expect(block['raw_text'], contains('06'));
            expect(block['raw_text'], contains('15'));
            final region = block['region'] as Map<String, dynamic>;
            final mapped = Rect.fromLTRB(
              (region['left'] as num) * (transform['a'] as num).toDouble(),
              (region['top'] as num) * (transform['d'] as num).toDouble(),
              (region['right'] as num) * (transform['a'] as num).toDouble(),
              (region['bottom'] as num) * (transform['d'] as num).toDouble(),
            );
            expect(mapped.left, greaterThanOrEqualTo(0));
            expect(mapped.top, greaterThanOrEqualTo(0));
            expect(mapped.right, lessThanOrEqualTo(source.width));
            expect(mapped.bottom, lessThanOrEqualTo(source.height));
            final intersection = mapped.intersect(ink);
            expect(intersection.width, greaterThan(0), reason: name);
            expect(intersection.height, greaterThan(0), reason: name);
            expect(
              intersection.width *
                  intersection.height /
                  (ink.width * ink.height),
              greaterThan(.70),
              reason: '$name actual date region must cover the rendered text',
            );
            expect(
              mapped.width * mapped.height / (ink.width * ink.height),
              lessThan(5),
              reason: '$name a whole-page region cannot pass by intersection',
            );
          }
        }
      });
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

/// Independent geometric oracle from synthetic ink, never from OCR output.
Rect _inkBounds(img.Image image) {
  var left = image.width, top = image.height, right = 0, bottom = 0;
  for (final pixel in image) {
    if (pixel.r < 128 && pixel.g < 128 && pixel.b < 128) {
      left = math.min(left, pixel.x);
      top = math.min(top, pixel.y);
      right = math.max(right, pixel.x + 1);
      bottom = math.max(bottom, pixel.y + 1);
    }
  }
  return Rect.fromPoints(
    Offset(left.toDouble(), top.toDouble()),
    Offset(right.toDouble(), bottom.toDouble()),
  );
}
