import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/foundation.dart'
    show kReleaseMode, LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:flutter/services.dart' show rootBundle;
import 'package:onnxruntime/onnxruntime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'ocr_model_store.dart';
import 'ocr_page_raster.dart';
import 'paddle_image_pipeline.dart';

/// Offline PP-OCRv5 detector/recognizer. Native inference and pixel work execute
/// in a dedicated isolate; the UI only exchanges bounded image bytes and evidence.
class OfflineOcrEngine {
  OfflineOcrEngine({Directory? modelRoot}) : _root = modelRoot {
    if (!_licensesRegistered) {
      _licensesRegistered = true;
      LicenseRegistry.addLicense(() async* {
        yield LicenseEntryWithLineBreaks([
          'PP-OCRv5 (PaddlePaddle; ONNX conversion Satoru Nakamura)',
        ], await rootBundle.loadString('assets/licenses/ppocrv5.txt'));
      });
    }
  }
  static bool _licensesRegistered = false;
  Directory? _root;
  SendPort? _cancelPort;
  bool _cancelled = false;
  bool _busy = false;
  bool _downloading = false;
  int _downloaded = 0;
  String? _setupError;
  Future<OcrModelStore> _store() async => OcrModelStore(
    _root ??= Directory(
      p.join(
        (await getApplicationSupportDirectory()).path,
        kReleaseMode ? 'default' : 'dev',
        'publication-ocr',
      ),
    ),
  );
  Future<String> availabilityJson() async {
    if (_downloading) {
      return jsonEncode({
        'Downloading': {
          'downloaded_bytes': _downloaded,
          'total_bytes': OcrModelStore.totalBytes,
        },
      });
    }
    if (_setupError != null) {
      return jsonEncode({
        'Failed': {'detail': _setupError},
      });
    }
    try {
      final directory = await (await _store()).readyDirectory();
      if (directory == null) {
        return jsonEncode({
          'ModelMissing': {
            'detail': 'PP-OCRv5 zh/ja/en model bundle is not installed or failed checksum verification',
          },
        });
      }
      final version = await Isolate.run(() => _probe(directory.path));
      return jsonEncode({'Ready': _provenance(version)});
    } on Object catch (error) {
      return jsonEncode({
        'Failed': {'detail': error.toString()},
      });
    }
  }

  Future<void> prepare({void Function(int, int?)? onProgress}) async {
    if (_downloading) throw StateError('Model setup is already running');
    _cancelled = false;
    _downloading = true;
    _downloaded = 0;
    _setupError = null;
    try {
      await (await _store()).prepare(
        onProgress: (received, total) {
          _downloaded = received;
          onProgress?.call(received, total);
        },
        cancelled: () => _cancelled,
      );
    } on Object catch (error) {
      _setupError = error.toString();
      rethrow;
    } finally {
      _downloading = false;
    }
  }

  void cancel() {
    _cancelled = true;
    _cancelPort?.send(true);
  }

  Future<void> dispose() async {
    cancel();
  }

  Future<String> recognize(String requestJson, Uint8List imageBytes) async {
    final identity = jsonDecode(requestJson) as Map<String, dynamic>;
    if (_busy) {
      return jsonEncode({
        'Failed': {'identity': identity, 'detail': 'OCR adapter is busy'},
      });
    }
    _busy = true;
    _cancelled = false;
    final receive = ReceivePort();
    Isolate? worker;
    try {
      if (imageBytes.length > 64 * 1024 * 1024) {
        throw StateError('Page exceeds encoded image limit');
      }
      if (sha256.convert(imageBytes).toString() != identity['image_sha256']) {
        throw StateError('Page bytes do not match request identity');
      }
      final directory = await (await _store()).readyDirectory();
      if (directory == null) {
        throw StateError(
          'OCR model bundle is not ready; complete model setup first',
        );
      }
      final raster = await OcrPageRaster.prepare(imageBytes);
      if (_cancelled) throw StateError('OCR cancelled');
      worker = await Isolate.spawn(
        _recognizeWorker,
        (
          receive.sendPort,
          directory.path,
          identity,
          raster.bytes,
          raster.scaleX,
          raster.scaleY,
        ),
        onError: receive.sendPort,
        onExit: receive.sendPort,
      );
      await for (final message in receive) {
        if (message is SendPort) {
          _cancelPort = message;
          if (_cancelled) message.send(true);
        } else if (message is String) {
          return message;
        } else {
          throw StateError('OCR worker exited unexpectedly: $message');
        }
      }
      throw StateError('OCR worker exited without a result');
    } on Object catch (error) {
      return jsonEncode({
        _cancelled ? 'Cancelled' : 'Failed': {
          'identity': identity,
          if (!_cancelled) 'detail': error.toString(),
        },
      });
    } finally {
      receive.close();
      worker?.kill();
      _cancelPort = null;
      _busy = false;
    }
  }
}

Map<String, Object?> _provenance(String runtimeVersion) => {
  'backend': 'PaddleOCR/ONNX Runtime CPU',
  'backend_version': 'onnxruntime-$runtimeVersion; eromi-db-ctc-v2',
  'model': 'PP-OCRv5_mobile_det+PP-OCRv5_mobile_rec; zh/ja/en',
  'model_version': OcrModelStore.revision,
  'model_sha256':
      'd262a9e6415859d3d7be127ee75aa4b06dac39a90bbbaa52aa04eeb7f06046ea',
};
OrtSession _session(
  String directory,
  int assetIndex,
  OrtSessionOptions options,
) => OrtSession.fromBuffer(
  File(p.join(directory, OcrModelStore.assets[assetIndex].name))
      .readAsBytesSync(),
  options,
);
String _probe(String directory) {
  final options = OrtSessionOptions()
    ..setIntraOpNumThreads(2)
    ..setInterOpNumThreads(1);
  OrtSession? detector, recognizer;
  try {
    detector = _session(directory, 0, options);
    recognizer = _session(directory, 1, options);
    return OrtEnv.version;
  } finally {
    recognizer?.release();
    detector?.release();
    options.release();
    OrtEnv.instance.release();
  }
}

Future<void> _recognizeWorker(
  (SendPort, String, Map<String, dynamic>, Uint8List, double, double) args,
) async {
  final (send, directory, identity, bytes, scaleX, scaleY) = args;
  final receive = ReceivePort();
  var cancelled = false;
  receive.listen((_) => cancelled = true);
  send.send(receive.sendPort);
  String? resultJson;
  OrtSessionOptions? options;
  OrtSession? detector, recognizer;
  Future<void> checkCancel() async {
    await Future<void>.delayed(Duration.zero);
    if (cancelled) throw StateError('OCR cancelled');
  }

  try {
    await checkCancel();
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info == null || info.width * info.height > 16000000) {
      throw StateError('Invalid Page or decode pixel limit exceeded');
    }
    final page = decoder!.decodeFrame(0);
    if (page == null || page.width * page.height > 16000000) {
      throw StateError('Invalid Page or decode pixel limit exceeded');
    }
    options = OrtSessionOptions()
      ..setIntraOpNumThreads(2)
      ..setInterOpNumThreads(1);
    detector = _session(directory, 0, options);
    recognizer = _session(directory, 1, options);
    final dictionary = (jsonDecode(
      File(p.join(directory, OcrModelStore.assets[2].name)).readAsStringSync(),
    ) as List).cast<String>();
    final blocks = <Map<String, Object?>>[];
    final qualityWarnings = <String>[];
    for (final angle in [0, 90]) {
      await checkCancel();
      final oriented = angle == 0 ? page : img.copyRotate(page, angle: 90);
      final detection = PaddleImagePipeline.detectionImage(oriented);
      final map = _run(detector, detection, true);
      final rows = ((map as List).first as List).first as List;
      final boxes = PaddleImagePipeline.detectionBoxes(
        rows,
        oriented.width,
        oriented.height,
      );
      for (final box in boxes) {
        await checkCancel();
        final crop = img.copyCrop(
          oriented,
          x: box.left,
          y: box.top,
          width: box.width,
          height: box.height,
        );
        ({String text, double confidence}) best = (text: '', confidence: 0);
        final vertical = PaddleImagePipeline.verticalLine(crop);
        final crops = [
          crop,
          for (final rotation in [90, 180, 270])
            img.copyRotate(crop, angle: rotation),
          ?vertical,
        ];
        for (final sample in crops) {
          await checkCancel();
          // An alternate rotated crop may be too wide; it is not a truncation of the requested Page range.
          if (48 * sample.width / sample.height > 1536) continue;
          final input = PaddleImagePipeline.recognitionImage(sample);
          final raw = _run(recognizer, input, false) as List;
          final result = PaddleImagePipeline.decodeCtc(
            raw.first as List,
            dictionary,
          );
          if (result.confidence > best.confidence) best = result;
        }
        if (best.text.trim().isEmpty) {
          qualityWarnings.add(
            'Detected text region is unreadable; manual inspection required',
          );
        } else if (best.confidence < 0.60) {
          qualityWarnings.add(
            'Uncertain OCR text: manual inspection required (${best.text})',
          );
        }
        final original = angle == 0
            ? box
            : OcrBox(
                box.top,
                page.height - box.right,
                box.bottom,
                page.height - box.left,
              );
        final duplicate = blocks.any(
          (block) =>
              block['raw_text'] == best.text &&
              _overlap(block['region']! as Map<String, int>, original) > 0.6,
        );
        if (!duplicate) {
          blocks.add({
            'raw_text': best.text,
            'region': original.toJson(),
            'confidence': best.text.isEmpty ? null : best.confidence,
          });
        }
        if (blocks.length > 256) {
          throw StateError('Page exceeds OCR text block budget');
        }
      }
    }
    await checkCancel();
    resultJson = jsonEncode({
      'Recognized': {
        'identity': identity,
        'provenance': _provenance(OrtEnv.version),
        'raw_text': blocks.map((b) => b['raw_text']).join('\n'),
        'blocks': blocks,
        'quality_warnings': qualityWarnings,
        'input_width': page.width,
        'input_height': page.height,
        'input_to_page': {
          'a': scaleX,
          'b': 0,
          'c': 0,
          'd': scaleY,
          'tx': 0,
          'ty': 0,
        },
      },
    });
  } on Object catch (error) {
    resultJson = jsonEncode({
      cancelled ? 'Cancelled' : 'Failed': {
        'identity': identity,
        if (!cancelled) 'detail': error.toString(),
      },
    });
  } finally {
    recognizer?.release();
    detector?.release();
    options?.release();
    if (options != null) OrtEnv.instance.release();
    receive.close();
  }
  send.send(resultJson);
}

Object? _run(OrtSession session, img.Image image, bool detection) {
  final input = OrtValueTensor.createTensorWithDataList(
    PaddleImagePipeline.tensor(image, detection: detection),
    [1, 3, image.height, image.width],
  );
  final options = OrtRunOptions();
  List<OrtValue?>? output;
  try {
    output = session.run(options, {session.inputNames.first: input});
    return output.first?.value;
  } finally {
    for (final value in output ?? <OrtValue?>[]) {
      value?.release();
    }
    options.release();
    input.release();
  }
}

double _overlap(Map<String, int> region, OcrBox box) {
  final left = region['left']! > box.left ? region['left']! : box.left;
  final right = region['right']! < box.right ? region['right']! : box.right;
  final top = region['top']! > box.top ? region['top']! : box.top;
  final bottom = region['bottom']! < box.bottom
      ? region['bottom']!
      : box.bottom;
  if (right <= left || bottom <= top) return 0;
  final intersection = (right - left) * (bottom - top);
  final area =
      (region['right']! - region['left']!) *
      (region['bottom']! - region['top']!);
  return intersection /
      (area < box.width * box.height ? area : box.width * box.height);
}
