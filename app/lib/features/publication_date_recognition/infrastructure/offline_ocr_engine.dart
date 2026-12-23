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
import 'ort_float_tensor.dart';
import 'paddle_image_pipeline.dart';
import 'ocr_processing_budget.dart';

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
        // The wrapper's MIT notice does not cover the native runtime itself.
        // Keep both shipped runtime versions' upstream notices available even
        // before inference initializes or on a platform with deferred testing.
        for (final version in ['1.15.1', '1.22.0']) {
          for (final file in ['LICENSE.txt', 'ThirdPartyNotices.txt']) {
            yield LicenseEntryWithLineBreaks(
              ['ONNX Runtime $version (native runtime)'],
              await rootBundle.loadString(
                'assets/licenses/onnxruntime-$version-$file',
              ),
            );
          }
        }
      });
    }
  }
  static bool _licensesRegistered = false;
  Directory? _root;
  Future<_OcrWorker>? _worker;
  String? _workerDirectory;
  bool _disposed = false;
  int _request = 0;
  Completer<void>? _active;
  Map<String, int> _lastTimings = const {};

  /// Measured microseconds for the last request; diagnostics never affect eligibility.
  Map<String, int> get lastTimings => _lastTimings;
  bool _cancelled = false;
  bool _busy = false;
  bool _downloading = false;
  int _downloaded = 0;
  String? _setupError;
  OcrModelStore? _preparationStore;
  Future<OcrModelStore> _store() async => OcrModelStore(
    _root ??= Directory(
      p.join(
        (await getApplicationSupportDirectory()).path,
        kReleaseMode ? 'default' : 'dev',
        'publication-ocr',
      ),
    ),
  );
  Future<_OcrWorker> _ensureWorker(String directory) async {
    if (_disposed) throw StateError('OCR engine is disposed');
    if (_workerDirectory != directory) {
      final previous = _worker;
      _worker = null;
      _workerDirectory = directory;
      if (previous != null) await (await previous).dispose();
    }
    final worker = _worker ??= _OcrWorker.start(directory);
    try {
      final ready = await worker;
      if (ready.closed.isCompleted) {
        await ready.dispose();
        if (identical(_worker, worker)) _worker = null;
        return await _ensureWorker(directory);
      }
      return ready;
    } on Object {
      if (identical(_worker, worker)) _worker = null;
      rethrow;
    }
  }

  Future<String> availabilityJson() async {
    if (_disposed) {
      return jsonEncode({
        'Failed': {'detail': 'OCR engine is disposed'},
      });
    }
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
      final worker = await _ensureWorker(directory.path);
      return jsonEncode({'Ready': _provenance(worker.version)});
    } on Object catch (error) {
      return jsonEncode({
        'Failed': {'detail': error.toString()},
      });
    }
  }

  Future<void> prepare({void Function(int, int?)? onProgress}) async {
    if (_disposed) throw StateError('OCR engine is disposed');
    if (_downloading) throw StateError('Model setup is already running');
    _cancelled = false;
    _downloading = true;
    _downloaded = 0;
    _setupError = null;
    try {
      final store = _preparationStore = await _store();
      await store.prepare(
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
      _preparationStore = null;
      _downloading = false;
    }
  }

  void cancel() {
    _cancelled = true;
    _preparationStore?.cancelPreparation();
    final worker = _worker;
    final request = _request;
    if (worker != null) {
      unawaited(_cancelWorker(worker, request));
    }
  }

  Future<void> _cancelWorker(Future<_OcrWorker> worker, int request) async {
    try {
      (await worker).cancel(request);
    } on Object {
      // A worker that failed to start has nothing to cancel.
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    cancel();
    await _active?.future;
    final worker = _worker;
    _worker = null;
    if (worker != null) {
      try {
        await (await worker).dispose();
      } on Object {
        /* Initialization already reported its failure. */
      }
    }
  }

  Future<String> recognize(String requestJson, Uint8List imageBytes) async {
    final identity = jsonDecode(requestJson) as Map<String, Object?>;
    if (_busy || _disposed) {
      return jsonEncode({
        'Failed': {
          'identity': identity,
          'detail': _disposed
              ? 'OCR engine is disposed'
              : 'OCR adapter is busy',
        },
      });
    }
    _busy = true;
    _cancelled = false;
    final active = _active = Completer<void>();
    final request = ++_request;
    final watch = Stopwatch()..start();
    final timings = <String, int>{};
    try {
      if (imageBytes.length > OcrProcessingBudget.encodedBytes) {
        throw StateError('Page exceeds encoded image limit');
      }
      if (sha256.convert(imageBytes).toString() != identity['image_sha256']) {
        throw StateError('Page bytes do not match request identity');
      }
      timings['image_hash_us'] = watch.elapsedMicroseconds;
      watch.reset();
      final directory = await (await _store()).readyDirectory();
      timings['model_integrity_us'] = watch.elapsedMicroseconds;
      if (directory == null) {
        throw StateError(
          'OCR model bundle is not ready; complete model setup first',
        );
      }
      if (_cancelled) throw StateError('OCR cancelled');
      watch.reset();
      final raster = await OcrPageRaster.prepare(imageBytes);
      timings['raster_us'] = watch.elapsedMicroseconds;
      if (_cancelled) throw StateError('OCR cancelled');
      watch.reset();
      final worker = await _ensureWorker(directory.path);
      timings['worker_ready_us'] = watch.elapsedMicroseconds;
      if (_cancelled) throw StateError('OCR cancelled');
      final response = await worker.recognize(request, identity, raster);
      timings.addAll(response.timings);
      return response.json;
    } on Object catch (error) {
      return jsonEncode({
        _cancelled ? 'Cancelled' : 'Failed': {
          'identity': identity,
          if (!_cancelled) 'detail': error.toString(),
        },
      });
    } finally {
      _lastTimings = Map.unmodifiable(timings);
      _busy = false;
      active.complete();
      if (identical(_active, active)) _active = null;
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

class _OcrResponse {
  const _OcrResponse(this.json, this.timings);
  final String json;
  final Map<String, int> timings;
}

class _OcrWorker {
  _OcrWorker(
    this.port,
    this.isolate,
    this.receive,
    this.version,
    this.subscription,
  );
  final SendPort port;
  final Isolate isolate;
  final ReceivePort receive;
  final String version;
  final StreamSubscription<Object?> subscription;
  Completer<_OcrResponse>? pending;
  int? request;
  final closed = Completer<void>();

  static Future<_OcrWorker> start(String directory) async {
    final receive = ReceivePort();
    final ready = Completer<(SendPort, String)>();
    _OcrWorker? worker;
    final subscription = receive.listen((Object? message) {
      if (message is (SendPort, String)) {
        ready.complete(message);
      } else if (message is (int, String, Map<String, int>)) {
        if (worker?.request == message.$1) {
          worker?.pending?.complete(_OcrResponse(message.$2, message.$3));
        }
      } else if (message == 'closed') {
        if (worker != null && !worker.closed.isCompleted) {
          worker.closed.complete();
        }
      } else {
        final error = StateError('OCR worker exited unexpectedly: $message');
        if (!ready.isCompleted) ready.completeError(error);
        final pending = worker?.pending;
        if (pending != null && !pending.isCompleted) {
          pending.completeError(error);
        }
        if (worker != null && !worker.closed.isCompleted) {
          worker.closed.complete();
        }
      }
    });
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(
        _workerMain,
        (receive.sendPort, directory),
        onError: receive.sendPort,
        onExit: receive.sendPort,
      );
      final (port, version) = await ready.future;
      return worker = _OcrWorker(port, isolate, receive, version, subscription);
    } on Object {
      isolate?.kill();
      await subscription.cancel();
      receive.close();
      rethrow;
    }
  }

  Future<_OcrResponse> recognize(
    int id,
    Map<String, Object?> identity,
    OcrPageRaster raster,
  ) async {
    final response = pending = Completer<_OcrResponse>();
    request = id;
    port.send((id, identity, raster.bytes, raster.scaleX, raster.scaleY));
    try {
      return await response.future;
    } finally {
      pending = null;
      request = null;
    }
  }

  void cancel(int id) => port.send(('cancel', id));
  Future<void> dispose() async {
    if (!closed.isCompleted) port.send('dispose');
    await closed.future;
    await subscription.cancel();
    receive.close();
  }
}

void _workerMain((SendPort, String) args) {
  final (send, directory) = args;
  final receive = ReceivePort();
  final options = OrtSessionOptions()
    ..setIntraOpNumThreads(2)
    ..setInterOpNumThreads(1);
  OrtSession? detector, recognizer;
  try {
    detector = _session(directory, 0, options);
    recognizer = _session(directory, 1, options);
    final dictionary = (jsonDecode(
      File(p.join(directory, OcrModelStore.assets[2].name)).readAsStringSync(),
    ) as List).cast<String>();
    final det = detector, rec = recognizer;
    var busy = false, cancelled = false, closing = false;
    int? current;
    void close() {
      recognizer?.release();
      detector?.release();
      options.release();
      OrtEnv.instance.release();
      receive.close();
      send.send('closed');
    }

    receive.listen((Object? message) async {
      if (message == 'dispose') {
        closing = true;
        cancelled = true;
        if (!busy) close();
      } else if (message is (String, int) && message.$1 == 'cancel') {
        if (current == message.$2) cancelled = true;
      } else if (message
          is (int, Map<String, Object?>, Uint8List, double, double)) {
        if (busy || closing) return;
        busy = true;
        cancelled = false;
        current = message.$1;
        final response = await _recognizePage(
          det,
          rec,
          dictionary,
          message.$2,
          message.$3,
          message.$4,
          message.$5,
          () => cancelled,
        );
        send.send((message.$1, response.json, response.timings));
        busy = false;
        current = null;
        if (closing) close();
      }
    });
    send.send((receive.sendPort, OrtEnv.version));
  } on Object catch (error) {
    recognizer?.release();
    detector?.release();
    options.release();
    OrtEnv.instance.release();
    receive.close();
    send.send(error.toString());
  }
}

Future<_OcrResponse> _recognizePage(
  OrtSession detector,
  OrtSession recognizer,
  List<String> dictionary,
  Map<String, Object?> identity,
  Uint8List bytes,
  double scaleX,
  double scaleY,
  bool Function() cancelled,
) async {
  final timings = <String, int>{};
  final watch = Stopwatch()..start();
  var detectionUs = 0, recognitionUs = 0;
  Future<void> checkCancel() async {
    await Future<void>.delayed(Duration.zero);
    if (cancelled()) throw StateError('OCR cancelled');
  }

  String resultJson;
  try {
    await checkCancel();
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info == null ||
        info.width * info.height > OcrProcessingBudget.decodedPixels) {
      throw StateError('Invalid Page or decode pixel limit exceeded');
    }
    final page = decoder!.decodeFrame(0);
    if (page == null ||
        page.width * page.height > OcrProcessingBudget.decodedPixels) {
      throw StateError('Invalid Page or decode pixel limit exceeded');
    }
    timings['decode_us'] = watch.elapsedMicroseconds;
    final blocks = <Map<String, Object?>>[];
    final qualityWarnings = <String>[];
    for (final angle in OcrProcessingBudget.pageAngles) {
      await checkCancel();
      final oriented = angle == 0 ? page : img.copyRotate(page, angle: 90);
      final detection = PaddleImagePipeline.detectionImage(oriented);
      final stage = Stopwatch()..start();
      final boxes = _run(detector, detection, true, (values, shape) {
        if (shape.length != 4 || shape.first != 1 || shape[1] != 1) {
          throw StateError('Unexpected detector output shape');
        }
        final rows = List<Float32List>.generate(
          shape[2],
          (row) => Float32List.sublistView(
            values,
            row * shape[3],
            (row + 1) * shape[3],
          ),
        );
        return PaddleImagePipeline.detectionBoxes(
          rows,
          oriented.width,
          oriented.height,
        );
      });
      detectionUs += stage.elapsedMicroseconds;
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
        // Materialize one alternate at a time: a detected region can cover most
        // of a Page, so retaining every full-size rotation multiplies peak memory.
        // The final null angle retains the same upright vertical reflow attempt.
        for (final rotation in OcrProcessingBudget.cropAngles) {
          await checkCancel();
          final sample = rotation == null
              ? PaddleImagePipeline.verticalLine(crop)
              : rotation == 0
              ? crop
              : img.copyRotate(crop, angle: rotation);
          if (sample == null) continue;
          // An alternate rotated crop may be too wide; it is not a truncation of the requested Page range.
          if (OcrProcessingBudget.recognitionHeight *
                  sample.width /
                  sample.height >
              OcrProcessingBudget.recognitionWidth) {
            continue;
          }
          final input = PaddleImagePipeline.recognitionImage(sample);
          final stage = Stopwatch()..start();
          final result = _run(recognizer, input, false, (values, shape) {
            if (shape.length != 3 ||
                shape.first != 1 ||
                shape[2] != dictionary.length + 2) {
              throw StateError('Unexpected recognizer output shape');
            }
            final steps = List<Float32List>.generate(
              shape[1],
              (step) => Float32List.sublistView(
                values,
                step * shape[2],
                (step + 1) * shape[2],
              ),
            );
            return PaddleImagePipeline.decodeCtc(steps, dictionary);
          });
          recognitionUs += stage.elapsedMicroseconds;
          if (result.confidence > best.confidence) best = result;
        }
        if (best.text.trim().isEmpty) {
          qualityWarnings.add(
            'Detected text region is unreadable; manual inspection required',
          );
        } else if (best.confidence < OcrProcessingBudget.confidenceWarning) {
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
      cancelled() ? 'Cancelled' : 'Failed': {
        'identity': identity,
        if (!cancelled()) 'detail': error.toString(),
      },
    });
  }
  timings['detection_us'] = detectionUs;
  timings['recognition_us'] = recognitionUs;
  timings['page_total_us'] = watch.elapsedMicroseconds;
  return _OcrResponse(resultJson, timings);
}

T _run<T>(
  OrtSession session,
  img.Image image,
  bool detection,
  T Function(Float32List values, List<int> shape) consume,
) {
  final input = OrtValueTensor.createTensorWithDataList(
    PaddleImagePipeline.tensor(image, detection: detection),
    [1, 3, image.height, image.width],
  );
  final options = OrtRunOptions();
  List<OrtValue?>? output;
  try {
    output = session.run(options, {session.inputNames.first: input});
    final tensor = output.first;
    if (tensor == null) throw StateError('Missing OCR output tensor');
    return OrtFloatTensor.read(tensor, consume);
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
