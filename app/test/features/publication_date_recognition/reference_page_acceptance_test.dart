import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_model_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const source = String.fromEnvironment('OCR_MODEL_SOURCE');
  const pagePath = String.fromEnvironment('OCR_REFERENCE_PAGE');
  const expected = String.fromEnvironment('OCR_REFERENCE_TEXT');
  const output = String.fromEnvironment('OCR_REFERENCE_OUTPUT');
  test(
    'user-authorized source remains readable with mapped evidence',
    () async {
      final root = await Directory.systemTemp.createTemp('ocr-reference-');
      final bundle = await Directory('${root.path}/bundle-reference').create();
      for (final asset in OcrModelStore.assets) {
        await File('$source/${asset.name}')
            .copy('${bundle.path}/${asset.name}');
      }
      await File('${root.path}/current.json').writeAsString(
        jsonEncode({
          'version': OcrModelStore.version,
          'directory': 'bundle-reference',
        }),
      );
      final engine = OfflineOcrEngine(modelRoot: root);
      addTearDown(engine.dispose);
      final bytes = await File(pagePath).readAsBytes();
      final watch = Stopwatch()..start();
      final response = jsonDecode(
        await engine.recognize(
          jsonEncode({
            'task_id': 'reference',
            'attempt_id': 'one',
            'comic_id': 'reference',
            'source_revision': 'private-copy',
            'page': {'ordinal': 0, 'location': 'reference'},
            'image_sha256': sha256.convert(bytes).toString(),
          }),
          bytes,
        ),
      ) as Map<String, dynamic>;
      if (output.isNotEmpty) {
        await File(output).writeAsString(
          jsonEncode({
            'milliseconds': watch.elapsedMilliseconds,
            'result': response,
          }),
        );
      }
      expect(response, contains('Recognized'));
      final observation = response['Recognized'] as Map<String, dynamic>;
      if (expected.isNotEmpty) {
        expect(observation['raw_text'], contains(expected));
      }
      expect(observation['blocks'], isNotEmpty);
    },
    skip: source.isEmpty || pagePath.isEmpty,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
