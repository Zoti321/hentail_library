import 'dart:convert';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real offline publication OCR initializes and recognizes zh ja rotated vertical',
    (tester) async {
      final engine = OfflineOcrEngine();
      addTearDown(engine.dispose);
      await tester.runAsync(() async {
        await engine.prepare();
        expect(jsonDecode(await engine.availabilityJson()), contains('Ready'));
        final image = img.Image(width: 1100, height: 220);
        img.fill(image, color: img.ColorRgb8(255, 255, 255));
        img.drawString(
          image,
          'First published 2024-06-15',
          font: img.arial48,
          x: 24,
          y: 64,
          color: img.ColorRgb8(0, 0, 0),
        );
        final pages = <String, Uint8List>{'english': img.encodePng(image)};
        final loader = FontLoader('OcrJapanese')
          ..addFont(
            rootBundle.load('assets/fonts/NotoSansJP-VariableFont_wght.ttf'),
          );
        await loader.load();
        Future<Uint8List> textPage(String text, {bool vertical = false}) async {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder);
          canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
          if (vertical) {
            var y = 30.0;
            for (final rune in text.runes) {
              final paragraph =
                  (ui.ParagraphBuilder(
                          ui.ParagraphStyle(
                            fontFamily: 'OcrJapanese',
                            fontSize: 32,
                          ),
                        )
                        ..pushStyle(
                          ui.TextStyle(color: const ui.Color(0xff000000)),
                        )
                        ..addText(String.fromCharCode(rune)))
                      .build()
                    ..layout(const ui.ParagraphConstraints(width: 100));
              canvas.drawParagraph(paragraph, ui.Offset(120, y));
              y += 42;
            }
          } else {
            final paragraph =
                (ui.ParagraphBuilder(
                        ui.ParagraphStyle(
                          fontFamily: 'OcrJapanese',
                          fontSize: 32,
                        ),
                      )
                      ..pushStyle(
                        ui.TextStyle(color: const ui.Color(0xff000000)),
                      )
                      ..addText(text))
                    .build()
                  ..layout(const ui.ParagraphConstraints(width: 1050));
            canvas.drawParagraph(paragraph, const ui.Offset(24, 40));
          }
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            vertical ? 320 : 1100,
            vertical ? 1000 : 220,
          );
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          picture.dispose();
          return data!.buffer.asUint8List();
        }

        pages['chinese'] = await textPage('初版发行 2024年6月15日');
        pages['japanese'] = await textPage('初版発行 2023年8月12日');
        pages['rotated'] = img.encodePng(
          img.copyRotate(img.decodePng(pages['japanese']!)!, angle: 90),
        );
        pages['vertical'] = await textPage('初版発行二〇二三年八月十二日', vertical: true);
        pages['reprint'] = await textPage('初版発行 2023年8月12日\n再版発行 2024年6月15日');
        for (final entry in pages.entries) {
          final watch = Stopwatch()..start();
          final json = jsonDecode(
            await engine.recognize(
              jsonEncode({
                'task_id': 'native-smoke',
                'attempt_id': entry.key,
                'comic_id': 'synthetic',
                'source_revision': 'fixture-v1',
                'page': {'ordinal': 0, 'location': entry.key},
                'image_sha256': sha256.convert(entry.value).toString(),
              }),
              entry.value,
            ),
          ) as Map<String, dynamic>;
          // ignore: avoid_print
          print(
            'OCR_NATIVE ${entry.key} ${watch.elapsedMilliseconds}ms ${jsonEncode(json)}',
          );
          expect(json, contains('Recognized'), reason: entry.key);
          final text =
              (json['Recognized'] as Map<String, dynamic>)['raw_text']
                  as String;
          expect(
            text,
            contains(
              entry.key == 'vertical'
                  ? '二〇二三'
                  : entry.key == 'english' || entry.key == 'chinese'
                  ? '2024'
                  : '2023',
            ),
          );
        }
        await engine.dispose();
      });
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
