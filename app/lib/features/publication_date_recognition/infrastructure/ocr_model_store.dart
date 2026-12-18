import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Immutable, versioned offline model bundle. Images never enter this downloader.
class OcrModelStore {
  OcrModelStore(this.root);
  final Directory root;
  HttpClient? _downloadClient;

  /// Interrupt pending headers and stalled bodies as well as chunk processing.
  void cancelPreparation() => _downloadClient?.close(force: true);
  static const version = 'ppocrv5-mobile-dc7e2271-v1';
  static const revision = 'dc7e2271c00d961a4c0a38dcebe23beb735ba33e';
  static const assets = <({String name, int size, String sha256})>[
    (
      name: 'PP-OCRv5_mobile_det.onnx',
      size: 4766440,
      sha256:
          '6bdf743af375b13fbbeeb47a91a40063af5bfb7a7f197f6df8cb990dc827e5d6',
    ),
    (
      name: 'PP-OCRv5_mobile_rec.onnx',
      size: 16537064,
      sha256:
          '1205c2e14cc3ecaf7a57fe14736521ded32489603c40d98e36fe4212a70d8be5',
    ),
    (
      name: 'PP-OCRv5_mobile_rec.dict.json',
      size: 110781,
      sha256:
          '02c0a0121c577dfa211f11de21084e3abd23478a77ea4fbdf71ee7a3e990a717',
    ),
  ];
  static const totalBytes = 21414285;
  static const license =
      'Apache-2.0; PaddlePaddle Authors; ONNX conversion Satoru Nakamura';
  Future<Directory?> readyDirectory() async {
    final pointer = File(p.join(root.path, 'current.json'));
    if (!await pointer.exists()) return null;
    try {
      final data =
          jsonDecode(await pointer.readAsString()) as Map<String, dynamic>;
      final directory = data['directory'] as String;
      if (data['version'] != version ||
          p.basename(directory) != directory ||
          !directory.startsWith('bundle-')) {
        return null;
      }
      final bundle = Directory(p.join(root.path, directory));
      for (final asset in assets) {
        if (!await verify(
          File(p.join(bundle.path, asset.name)),
          asset.size,
          asset.sha256,
        )) {
          return null;
        }
      }
      return bundle;
    } on Object {
      return null;
    }
  }

  static Future<bool> verify(File file, int size, String digest) async {
    if (!await file.exists() || await file.length() != size) return false;
    return (await sha256.bind(file.openRead()).first).toString() == digest;
  }

  /// Downloads to an unpublished generation, verifies every byte and atomically
  /// publishes a pointer. Interrupted generations remain unreferenced, never ready.
  Future<void> prepare({
    void Function(int, int?)? onProgress,
    bool Function()? cancelled,
  }) async {
    if (await readyDirectory() != null) return;
    await root.create(recursive: true);
    final suffix = '${DateTime.now().microsecondsSinceEpoch}-$pid';
    final staging = Directory(p.join(root.path, 'staging-$suffix'));
    await staging.create();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    _downloadClient = client;
    var received = 0;
    try {
      for (final asset in assets) {
        if (cancelled?.call() ?? false) {
          throw StateError('Model setup cancelled');
        }
        final uri = Uri.parse(
          'https://huggingface.co/nakamura196/ppocrv5-mobile-web-onnx/resolve/$revision/${asset.name}',
        );
        final response = await (await client.getUrl(uri))
            .close()
            .timeout(const Duration(seconds: 60));
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException(
            'Model download HTTP ${response.statusCode}',
            uri: uri,
          );
        }
        final file = File(p.join(staging.path, asset.name));
        final sink = file.openWrite();
        var count = 0;
        try {
          await for (final chunk in response.timeout(
            const Duration(seconds: 60),
          )) {
            if (cancelled?.call() ?? false) {
              throw StateError('Model setup cancelled');
            }
            count += chunk.length;
            if (count > asset.size) {
              throw StateError('Model exceeds manifest size');
            }
            sink.add(chunk);
            received += chunk.length;
            onProgress?.call(received, totalBytes);
          }
        } finally {
          await sink.flush();
          await sink.close();
        }
        if (!await verify(file, asset.size, asset.sha256)) {
          throw StateError('Model checksum or size mismatch: ${asset.name}');
        }
      }
      if (cancelled?.call() ?? false) throw StateError('Model setup cancelled');
      final bundleName = 'bundle-$suffix';
      await staging.rename(p.join(root.path, bundleName));
      final pointer = File(p.join(root.path, 'current-$suffix.json'));
      await pointer.writeAsString(
        jsonEncode({
          'version': version,
          'directory': bundleName,
          'license': license,
          'scripts': ['zh-Hans', 'zh-Hant', 'ja', 'en'],
          'assets': [
            for (final a in assets)
              {'name': a.name, 'size': a.size, 'sha256': a.sha256},
          ],
        }),
        flush: true,
      );
      await pointer.rename(p.join(root.path, 'current.json'));
    } finally {
      if (identical(_downloadClient, client)) _downloadClient = null;
      client.close(force: true);
    }
  }
}
