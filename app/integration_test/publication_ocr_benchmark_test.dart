import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_model_store.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_processing_budget.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:hentai_library/src/rust/frb_generated.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

import 'support/process_memory_measurement.dart';

/// Explicit opt-in measurement, excluded from ordinary unit tests and Watch.
/// Paths refer to the target device, not necessarily the invoking computer.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('OCR_BENCHMARK');
  testWidgets(
    'publication OCR reproducible benchmark',
    (tester) async {
      await tester.runAsync(_benchmark);
    },
    skip: !enabled,
    timeout: const Timeout(Duration(hours: 2)),
  );
}

Future<void> _benchmark() async {
  const imagesPath = String.fromEnvironment('OCR_BENCH_IMAGES');
  const modelRoot = String.fromEnvironment('OCR_BENCH_MODELS');
  const outputPath = String.fromEnvironment('OCR_BENCH_OUTPUT');
  const device = String.fromEnvironment('OCR_BENCH_DEVICE');
  const revision = String.fromEnvironment('OCR_BENCH_REVISION');
  const build = String.fromEnvironment('OCR_BENCH_BUILD');
  const repeats = int.fromEnvironment(
    'OCR_BENCH_WARM_REPEATS',
    defaultValue: 3,
  );
  const packageBytes = int.fromEnvironment('OCR_BENCH_PACKAGE_BYTES');
  const nativeBytes = int.fromEnvironment('OCR_BENCH_NATIVE_BYTES');
  if ([
        imagesPath,
        modelRoot,
        outputPath,
        device,
        revision,
        build,
      ].any((value) => value.isEmpty) ||
      repeats < 1) {
    throw ArgumentError(
      'Explicit paths, device, revision, build and repeats >= 1 required',
    );
  }
  final output = File(outputPath).absolute;
  // Avoid accidentally publishing observations in the repository.
  var ancestor = Directory.current.absolute;
  while (true) {
    if (await File(p.join(ancestor.path, '.git')).exists() ||
        await Directory(p.join(ancestor.path, '.git')).exists()) {
      if (p.isWithin(ancestor.path, output.path)) {
        throw ArgumentError('Benchmark output must be outside the checkout');
      }
      break;
    }
    final parent = ancestor.parent;
    if (parent.path == ancestor.path) break;
    ancestor = parent;
  }
  if (await output.exists()) throw StateError('Output already exists');
  final manifestBytes = await File(imagesPath).readAsBytes();
  final manifest =
      jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
  final images = manifest['images'] as List<dynamic>;
  final ids = <String>{};
  final root = await Directory.systemTemp.createTemp('eromi-ocr-benchmark-');
  final resources = await Directory(p.join(root.path, 'resources')).create();
  for (final item in images.cast<Map<String, dynamic>>()) {
    final id = item['id'] as String;
    final name = item['file'] as String;
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id) ||
        !ids.add(id) ||
        p.basename(name) != name ||
        !name.toLowerCase().endsWith('.png')) {
      throw FormatException('Unique simple IDs and PNG basenames required');
    }
    final bytes = await File(p.join(p.dirname(imagesPath), name)).readAsBytes();
    if (sha256.convert(bytes).toString() != item['sha256']) {
      throw StateError('Image checksum mismatch: $id');
    }
    final book = await Directory(p.join(resources.path, id)).create();
    await File(p.join(book.path, '001.png')).writeAsBytes(bytes);
  }
  if (ids.isEmpty) throw StateError('Empty corpus');
  await RustLib.init();
  initDbFrb(appDataDir: root.path, dbFileName: 'benchmark');
  final library = createLocalLibraryFrb(rootPath: resources.path);
  await syncLibraryFrb(
    handle: createSyncHandleFrb(),
    scanMode: SyncScanModeDto.full,
    syncAll: false,
    targetLibraryId: library.libraryId,
    credentials: [],
  ).drain<void>();
  final records = <Map<String, Object?>>[];
  Map<String, dynamic>? provenance;
  final oldOverrides = HttpOverrides.current;
  HttpOverrides.global = _NoNetwork();
  try {
    for (final id in ids) {
      final engine = OfflineOcrEngine(modelRoot: Directory(modelRoot));
      final gateway = FrbPublicationRecognitionGateway(engine);
      try {
        for (var repeat = 0; repeat <= repeats; repeat++) {
          final rss = _RssSampler()..start();
          final attemptClock = Stopwatch()..start();
          try {
            final readyClock = Stopwatch()..start();
            final ready = jsonDecode(
              await engine.availabilityJson(),
            ) as Map<String, dynamic>;
            readyClock.stop();
            if (ready['Ready'] is! Map<String, dynamic>) {
              throw StateError('Preinstalled verified models required: $ready');
            }
            provenance = ready['Ready'] as Map<String, dynamic>;
            final clock = Stopwatch()..start();
            final task = await gateway.start(
              libraryId: library.libraryId,
              comicIds: [
                comicIdFromPathFrb(rawPath: p.join(resources.path, id)),
              ],
              trailingPages: 1,
              requireConfirmation: true,
            );
            final report = await gateway.run(task).last;
            clock.stop();
            final entry = report.latestEntries.single;
            final dates =
                entry.candidates
                    .where((candidate) => candidate.status != 'Excluded')
                    .map((candidate) => candidate.date)
                    .whereType<String>()
                    .toSet()
                    .toList()
                  ..sort();
            final safe = entry.safeCandidate;
            final eligibleDates = entry.candidates
                .where((candidate) => candidate.index == safe)
                .map((candidate) => candidate.date)
                .whereType<String>()
                .toList();
            final eligible =
                entry.autoApplyEligible == true && eligibleDates.length == 1;
            records.add({
              'id': id,
              'phase': repeat == 0 ? 'cold_worker' : 'warm_worker',
              'repeat': repeat,
              'readiness_us': readyClock.elapsedMicroseconds,
              'latency_ms': clock.elapsedMicroseconds / 1000,
              'stage_us': engine.lastTimings,
              'raw_text': entry.evidence
                  .map((evidence) => evidence.text)
                  .join('\n'),
              'candidate_dates': dates,
              'candidates': [
                for (final candidate in entry.candidates)
                  {
                    'date': candidate.date,
                    'status': candidate.status,
                    'text': candidate.text,
                  },
              ],
              'classification': entry.needsRetry
                  ? 'failed'
                  : eligible
                  ? 'eligible'
                  : entry.candidates.isEmpty
                  ? 'not_found'
                  : 'unresolved',
              'date': eligible ? eligibleDates.single : null,
              'execution': entry.execution,
              'outcome': entry.outcome,
              'extraction': entry.extraction,
              'auto_apply_eligible': entry.autoApplyEligible,
              'auto_apply_blockers': entry.autoApplyBlockers,
              'warnings': [
                for (final warning in entry.warnings) warning.detail,
              ],
              'errors': entry.errors,
              'rss': rss.snapshot(),
              'raw_report': jsonDecode(
                await publicationDateReportFrb(taskId: report.id),
              ),
            });
          } on Object catch (error) {
            records.add({
              'id': id,
              'phase': repeat == 0 ? 'cold_worker' : 'warm_worker',
              'repeat': repeat,
              'latency_ms': attemptClock.elapsedMicroseconds / 1000,
              'readiness_us': null,
              'stage_us': null,
              'raw_text': '',
              'candidate_dates': <String>[],
              'candidates': [],
              'classification': 'failed',
              'date': null,
              'execution': 'Failed',
              'outcome': 'Failed',
              'errors': [error.toString()],
              'rss': rss.snapshot(),
              'failure_scope': 'attempt wall time; includes readiness; stage timing unavailable',
            });
          } finally {
            rss.stop();
          }
        }
      } finally {
        await gateway.dispose();
      }
    }
  } finally {
    HttpOverrides.global = oldOverrides;
  }
  final actualProvenance =
      provenance ??
      {
        'backend': 'PaddleOCR/ONNX Runtime CPU (not initialized)',
        'backend_version': 'unavailable; all initialization attempts failed',
        'model_version': OcrModelStore.version,
      };
  await output.parent.create(recursive: true);
  await output.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert({
      'schema_version': 2,
      'images_manifest_sha256': sha256.convert(manifestBytes).toString(),
      'corpus_sha256': manifest['corpus_sha256'],
      'platform': Platform.operatingSystem,
      'os_version': Platform.operatingSystemVersion,
      'device': device,
      'dart_version': Platform.version,
      'revision': revision,
      'build': build,
      'backend': actualProvenance['backend'],
      'engine_version': actualProvenance['backend_version'],
      'model': jsonEncode(actualProvenance),
      'warm_repeats': repeats,
      'processing_budget': {'pages_per_comic': 1, 'require_confirmation': true, ...OcrProcessingBudget.measurement},
      'measurement': 'production OCR + Rust report; readiness separately timed; no writeback',
      'cold_scope': 'new worker/session per sample; process, OS file cache and Rust DB retained',
      'memory_scope': 'whole-process RSS sampled every 20ms plus endpoints; not native-only or OS peak',
      'memory_measurement_source': processRssMeasurementSource,
      'model_bytes': OcrModelStore.totalBytes,
      'package_bytes': packageBytes > 0 ? packageBytes : null,
      'native_bytes': nativeBytes > 0 ? nativeBytes : null,
      'results': records,
    })}\n',
    flush: true,
  );
}

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('Benchmark requires preinstalled offline models');
}

class _RssSampler {
  _RssSampler() {
    _peak = _baseline.bytes;
  }

  Timer? _timer;
  final ProcessRssReading _baseline = readProcessRss();
  int? _peak;
  int _unavailableSamples = 0;
  String? _lastError;
  void start() {
    _sample();
    _timer = Timer.periodic(const Duration(milliseconds: 20), (_) => _sample());
  }

  ProcessRssReading _sample() {
    final reading = readProcessRss();
    final bytes = reading.bytes;
    if (bytes != null) {
      if (_peak == null || bytes > _peak!) _peak = bytes;
    } else {
      _unavailableSamples++;
      _lastError = reading.unavailableReason;
    }
    return reading;
  }

  Map<String, Object?> snapshot() {
    final endpoint = _sample();
    return {
      'baseline_bytes': _baseline.bytes,
      'sampled_peak_bytes': _peak,
      'endpoint_bytes': endpoint.bytes,
      'measurement_source': processRssMeasurementSource,
      'unavailable_samples': _unavailableSamples,
      'baseline_unavailable_reason': _baseline.unavailableReason,
      'last_unavailable_reason': _lastError,
    };
  }

  void stop() => _timer?.cancel();
}
