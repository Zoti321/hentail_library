import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_model_store.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

/// Downloads the real pinned bundle twice into fresh isolated storage.
/// The injected failure rejects current-isolate HTTP creation; it does not
/// establish OS-wide network isolation. Temporary generations remain intact.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('OCR_MODEL_RECOVERY');
  testWidgets(
    'fresh model setup failure retries and corrupt models repair',
    (tester) async {
      await tester.runAsync(() async {
        final root = await Directory.systemTemp.createTemp(
          'eromi-model-recovery-',
        );
        var engine = OfflineOcrEngine(modelRoot: root);
        addTearDown(() => engine.dispose());
        final pointer = File(p.join(root.path, 'current.json'));
        expect(await pointer.exists(), isFalse);
        expect(
          jsonDecode(await engine.availabilityJson()),
          isNot(contains('Ready')),
        );
        await HttpOverrides.runZoned(
          () async {
            await expectLater(engine.prepare(), throwsStateError);
          },
          createHttpClient: (_) =>
              throw StateError('Injected setup transport failure'),
        );
        expect(jsonDecode(await engine.availabilityJson()), contains('Failed'));
        expect(await pointer.exists(), isFalse);

        Future<void> downloadVerifiedBundle() async {
          var received = 0;
          await engine.prepare(
            onProgress: (bytes, total) {
              expect(bytes, greaterThanOrEqualTo(received));
              expect(total, OcrModelStore.totalBytes);
              received = bytes;
            },
          );
          expect(
            received,
            OcrModelStore.totalBytes,
            reason: 'Fresh setup/repair must download actual pinned bytes',
          );
          expect(
            jsonDecode(await engine.availabilityJson()),
            contains('Ready'),
          );
        }

        Future<void> recognizeDate(String attempt) async {
          final page = img.Image(width: 1100, height: 220);
          img.fill(page, color: img.ColorRgb8(255, 255, 255));
          img.drawString(
            page,
            'First published 2024-06-15',
            font: img.arial48,
            x: 24,
            y: 64,
            color: img.ColorRgb8(0, 0, 0),
          );
          final bytes = img.encodePng(page);
          final identity = {
            'task_id': 'synthetic-model-recovery',
            'attempt_id': attempt,
            'comic_id': 'synthetic',
            'source_revision': 'fixture-v1',
            'page': {'ordinal': 0, 'location': 'synthetic.png'},
            'image_sha256': sha256.convert(bytes).toString(),
          };
          final result = jsonDecode(
            await engine.recognize(jsonEncode(identity), bytes),
          ) as Map<String, dynamic>;
          expect(result, contains('Recognized'));
          final observation = result['Recognized'] as Map<String, dynamic>;
          expect(observation['identity'], identity);
          expect(observation['raw_text'], contains('2024'));
          expect(observation['raw_text'], contains('06'));
          expect(observation['raw_text'], contains('15'));
        }

        await downloadVerifiedBundle();
        await recognizeDate('after-first-download');
        final originalPointer = await pointer.readAsString();
        final manifest = jsonDecode(originalPointer) as Map<String, dynamic>;
        final asset = OcrModelStore.assets.first;
        final corruptFile = File(
          p.join(root.path, manifest['directory'] as String, asset.name),
        );
        await engine.dispose();
        // Mutate one byte in this explicitly selected isolated model file. Avoid
        // platform-dependent append semantics and preserve the declared length.
        final original = await corruptFile.readAsBytes();
        original[0] ^= 0xff;
        await corruptFile.writeAsBytes(original, flush: true);
        expect(await corruptFile.length(), asset.size);
        engine = OfflineOcrEngine(modelRoot: root);
        expect(
          jsonDecode(await engine.availabilityJson()),
          isNot(contains('Ready')),
        );
        expect(
          await pointer.readAsString(),
          originalPointer,
          reason: 'Integrity rejection must not publish replacement state',
        );
        await downloadVerifiedBundle();
        expect(await pointer.readAsString(), isNot(originalPointer));
        expect(
          await corruptFile.exists(),
          isTrue,
          reason: 'Repair retains old generations for manual cleanup',
        );
        await recognizeDate('after-repair');
        await engine.dispose();
        engine = OfflineOcrEngine(modelRoot: root);
        await HttpOverrides.runZoned(
          () async {
            expect(
              jsonDecode(await engine.availabilityJson()),
              contains('Ready'),
            );
            await recognizeDate('reopened-current-isolate-http-denied');
          },
          createHttpClient: (_) =>
              throw StateError('Prepared model must not download'),
        );
      });
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
