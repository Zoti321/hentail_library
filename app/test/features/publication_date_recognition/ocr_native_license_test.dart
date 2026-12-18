import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled native runtime notices retain upstream bytes and appear in license export', () async {
    const expected = {
      'onnxruntime-1.15.1-LICENSE.txt':
          '2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c',
      'onnxruntime-1.22.0-LICENSE.txt':
          '2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c',
      'onnxruntime-1.15.1-ThirdPartyNotices.txt':
          'e2f0c1fa97141c2fb91484bb9016ed0a558534bab537c90ee12ce471412aa4d0',
      'onnxruntime-1.22.0-ThirdPartyNotices.txt':
          'e9e90971a8e75a9a8ac0c6412e29c1202d079998389915aa485f46c816c3b4cc',
    };
    for (final asset in expected.entries) {
      final bytes = await rootBundle.load('assets/licenses/${asset.key}');
      expect(
        sha256
            .convert(
              bytes.buffer.asUint8List(
                bytes.offsetInBytes,
                bytes.lengthInBytes,
              ),
            )
            .toString(),
        asset.value,
        reason: 'Keep pinned upstream attribution files verbatim',
      );
    }
    final engine = OfflineOcrEngine();
    addTearDown(engine.dispose);
    final entries = await LicenseRegistry.licenses
        .where(
          (entry) =>
              entry.packages.any((name) => name.startsWith('ONNX Runtime ')),
        )
        .toList();
    for (final version in ['1.15.1', '1.22.0']) {
      final notices = entries
          .where(
            (entry) => entry.packages.contains(
              'ONNX Runtime $version (native runtime)',
            ),
          )
          .toList();
      expect(notices, hasLength(2));
      final texts = notices
          .map((entry) => entry.paragraphs.map((p) => p.text).join('\n'))
          .toList();
      expect(
        texts.any(
          (text) =>
              text.contains('MIT License') &&
              text.contains('Copyright (c) Microsoft Corporation'),
        ),
        isTrue,
      );
      expect(
        texts.any(
          (text) =>
              text.contains('THIRD PARTY SOFTWARE NOTICES AND INFORMATION') &&
              text.contains('Do Not Translate or Localize'),
        ),
        isTrue,
      );
    }
  });
}
