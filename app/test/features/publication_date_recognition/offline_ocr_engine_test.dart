import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_model_store.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/paddle_image_pipeline.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';
import 'package:hentai_library/src/rust/api/sync.dart';

import '../../frb_wire/frb_wire_harness.dart';

class _LocalDownloadClient implements HttpClient {
  _LocalDownloadClient(this.client, this.port);
  final HttpClient client;
  final int port;
  @override
  set connectionTimeout(Duration? value) => client.connectionTimeout = value;
  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      client.getUrl(Uri.parse('http://127.0.0.1:$port${url.path}'));
  @override
  void close({bool force = false}) => client.close(force: force);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final sendHeaders in [false, true]) {
    test(
      'setup cancellation interrupts stalled ${sendHeaders ? 'body' : 'headers'}',
      () async {
        final root = await Directory.systemTemp.createTemp(
          'eromi-ocr-stalled-',
        );
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final arrived = Completer<void>();
        final subscription = server.listen((request) async {
          if (sendHeaders) {
            request.response.contentLength = 100;
            request.response.add([1]);
            await request.response.flush();
          }
          arrived.complete();
        });
        final engine = OfflineOcrEngine(modelRoot: root);
        final client = HttpClient()..findProxy = (_) => 'DIRECT';
        addTearDown(() async {
          await engine.dispose();
          await server.close(force: true);
          await subscription.cancel();
        });
        await HttpOverrides.runZoned(() async {
          final preparation = engine.prepare();
          final failed = expectLater(preparation, throwsA(isA<Exception>()));
          await arrived.future.timeout(const Duration(seconds: 5));
          engine.cancel();
          await failed.timeout(const Duration(seconds: 5));
          expect(await File('${root.path}/current.json').exists(), isFalse);
        }, createHttpClient: (_) => _LocalDownloadClient(client, server.port));
      },
    );
  }
  test('disposed engines reject new work rather than reinitializing', () async {
    final root = await Directory.systemTemp.createTemp('eromi-ocr-dispose-');
    final engine = OfflineOcrEngine(modelRoot: root);
    await engine.dispose();
    expect(jsonDecode(await engine.availabilityJson()), contains('Failed'));
    final result = jsonDecode(
      await engine.recognize(
        '{}',
        img.encodePng(img.Image(width: 1, height: 1)),
      ),
    );
    expect(result, contains('Failed'));
  });
  test(
    'missing or corrupt bundle is unavailable without downloading',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'eromi-ocr-readiness-',
      );
      final engine = OfflineOcrEngine(modelRoot: root);
      addTearDown(engine.dispose);
      expect(
        jsonDecode(await engine.availabilityJson()),
        contains('ModelMissing'),
      );
      expect(await root.list().toList(), isEmpty);
      final page = img.Image(width: 10, height: 10);
      final bytes = img.encodePng(page);
      final result = jsonDecode(
        await engine.recognize(
          jsonEncode({'image_sha256': sha256.convert(bytes).toString()}),
          bytes,
        ),
      );
      expect(result, contains('Failed'));
    },
  );
  test('CTC collapses repeated symbols, preserves blank-separated doubles and space', () {
    List<double> token(int n) => [
      for (var i = 0; i < 5; i++) i == n ? 0.9 : 0.025,
    ];
    final result = PaddleImagePipeline.decodeCtc(
      [token(1), token(1), token(0), token(1), token(2), token(4), token(3)],
      ['A', 'B', 'C'],
    );
    expect(result.text, 'AAB C');
    expect(result.confidence, closeTo(0.9, 0.001));
  });
  test('integrity checks reject changed bytes and cancelled staging never publishes', () async {
    final root = await Directory.systemTemp.createTemp('eromi-ocr-integrity-');
    final file = File('${root.path}/fixture');
    await file.writeAsString('hello');
    expect(
      await OcrModelStore.verify(
        file,
        5,
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      ),
      isTrue,
    );
    await file.writeAsString('jello');
    expect(
      await OcrModelStore.verify(
        file,
        5,
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824',
      ),
      isFalse,
    );
    final store = OcrModelStore(root);
    await expectLater(store.prepare(cancelled: () => true), throwsStateError);
    expect(await store.readyDirectory(), isNull);
    expect(await File('${root.path}/current.json').exists(), isFalse);
  });
  const source = String.fromEnvironment('OCR_MODEL_SOURCE');
  test(
    'real offline negative corpus does not invent complete publication dates',
    () async {
      final root = await Directory.systemTemp.createTemp('eromi-ocr-negative-');
      final resources = await Directory('${root.path}/resources').create();
      // These original synthetic strings are not copied from user material.
      const samples = {
        'no-date': 'All rights reserved',
        'contact-digits': 'contact2024-06-15@example.org',
        'partial-date': 'First published 2024-06',
      };
      final paths = <String, String>{};
      for (final sample in samples.entries) {
        final book = await Directory('${resources.path}/${sample.key}')
            .create();
        final image = img.Image(width: 1200, height: 180);
        img.fill(image, color: img.ColorRgb8(255, 255, 255));
        img.drawString(
          image,
          sample.value,
          font: img.arial48,
          x: 24,
          y: 56,
          color: img.ColorRgb8(0, 0, 0),
        );
        await File('${book.path}/001.png').writeAsBytes(img.encodePng(image));
        paths[sample.key] = book.path;
      }
      await initRustLibForWireTest();
      initDbFrb(appDataDir: root.path, dbFileName: 'negative');
      final library = createLocalLibraryFrb(rootPath: resources.path);
      await syncLibraryFrb(
        handle: createSyncHandleFrb(),
        scanMode: SyncScanModeDto.full,
        syncAll: false,
        targetLibraryId: library.libraryId,
        credentials: [],
      ).drain<void>();
      final ids = {
        for (final entry in paths.entries)
          comicIdFromPathFrb(rawPath: entry.value): entry.key,
      };
      final modelRoot = await Directory('${root.path}/models').create();
      final bundle = await Directory('${modelRoot.path}/bundle-negative')
          .create();
      for (final asset in OcrModelStore.assets) {
        await File('$source/${asset.name}')
            .copy('${bundle.path}/${asset.name}');
      }
      await File('${modelRoot.path}/current.json').writeAsString(
        jsonEncode({
          'version': OcrModelStore.version,
          'directory': 'bundle-negative',
        }),
      );
      final engine = OfflineOcrEngine(modelRoot: modelRoot);
      addTearDown(engine.dispose);
      final availability = await engine.availabilityJson();
      expect(jsonDecode(availability), contains('Ready'));
      const task = 'synthetic-negative-corpus';
      await startPublicationDateRecognitionFrb(
        configJson: jsonEncode({
          'request_id': task,
          'library_id': library.libraryId,
          'comic_ids': ids.keys.toList(),
          'trailing_pages': 10,
          'require_confirmation': false,
        }),
      );
      Map<String, dynamic>? report;
      final observations = <String, Map<String, dynamic>>{};
      await for (final event in runPublicationDateRecognitionFrb(
        taskId: task,
        availabilityJson: availability,
      )) {
        if (event.requestJson != null) {
          final response = await engine.recognize(
            event.requestJson!,
            event.imageBytes,
          );
          final result = jsonDecode(response) as Map<String, dynamic>;
          expect(result, contains('Recognized'));
          final observation = result['Recognized'] as Map<String, dynamic>;
          final identity = observation['identity'] as Map<String, dynamic>;
          final name = ids[identity['comic_id']]!;
          observations[name] = observation;
          // Check the dangerous text was actually read, so dropping all text
          // cannot make a false-positive acceptance test pass.
          final text = observation['raw_text'] as String;
          expect(
            text,
            contains(switch (name) {
              'contact-digits' => '2024-06-15',
              'partial-date' => '2024-06',
              _ => 'rights',
            }),
          );
          expect(
            await submitPublicationDateOcrFrb(resultJson: response),
            isTrue,
          );
        }
        if (event.reportJson != null) {
          report = jsonDecode(event.reportJson!) as Map<String, dynamic>;
        }
      }
      expect(observations.keys, unorderedEquals(samples.keys));
      expect(report, isNotNull);
      expect(report!['state'], 'Complete');
      final entries = (report['entries'] as List).cast<Map<String, dynamic>>();
      expect(entries, hasLength(3));
      for (final entry in entries) {
        final snapshot = entry['snapshot'] as Map<String, dynamic>;
        final id = snapshot['comic_id'] as String;
        final name = ids[id]!;
        final result = entry['result'] as Map<String, dynamic>;
        final extraction = result['extraction'] as Map<String, dynamic>;
        final candidates = (extraction['candidates'] as List)
            .cast<Map<String, dynamic>>();
        expect(extraction['automatic_date'], isNull, reason: name);
        expect(
          candidates.where((candidate) => candidate['normalized_date'] != null),
          isEmpty,
          reason: name,
        );
        if (name == 'partial-date') {
          expect(entry['outcome'], 'Unresolved');
          expect(candidates, hasLength(1));
          expect(candidates.single['precision'], 'Month');
          expect(candidates.single['timestamp_ms'], isNull);
        } else {
          expect(entry['outcome'], 'NotFound', reason: name);
          expect(candidates, isEmpty, reason: name);
        }
        expect(entry['decisions'], isEmpty, reason: name);
        final comic = (await findComicByIdFrb(comicId: id))!;
        expect(comic.publishedAt, isNull, reason: name);
        expect(comic.locks.publishedAt, isFalse, reason: name);
        // ignore: avoid_print
        print(
          'Synthetic negative $name: ${jsonEncode({'text': observations[name]!['raw_text'], 'outcome': entry['outcome'], 'extraction': extraction})}',
        );
      }
    },
    skip: source.isEmpty || !const bool.fromEnvironment('OCR_NEGATIVE_CORPUS'),
    timeout: const Timeout(Duration(minutes: 6)),
  );
  test(
    'real offline Windows ONNX reads synthetic copyright evidence',
    () async {
      final root = await Directory.systemTemp.createTemp('eromi-ocr-runtime-');
      final bundle = await Directory('${root.path}/bundle-smoke').create();
      for (final asset in OcrModelStore.assets) {
        await File('$source/${asset.name}')
            .copy('${bundle.path}/${asset.name}');
      }
      await File('${root.path}/current.json').writeAsString(
        jsonEncode({
          'version': OcrModelStore.version,
          'directory': 'bundle-smoke',
        }),
      );
      final engine = OfflineOcrEngine(modelRoot: root);
      final readinessWatch = Stopwatch()..start();
      expect(jsonDecode(await engine.availabilityJson()), contains('Ready'));
      // ignore: avoid_print
      print('Native model readiness: ${readinessWatch.elapsedMilliseconds}ms');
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
      final bytes = img.encodePng(image);
      final result = jsonDecode(
        await engine.recognize(
          jsonEncode({
            'task_id': 'test',
            'attempt_id': 'one',
            'comic_id': 'sample',
            'source_revision': 'synthetic',
            'page': {'ordinal': 0, 'location': 'synthetic.png'},
            'image_sha256': sha256.convert(bytes).toString(),
          }),
          bytes,
        ),
      ) as Map<String, dynamic>;
      // ignore: avoid_print
      print(jsonEncode(result));
      expect(result, contains('Recognized'));
      final observation = result['Recognized'] as Map<String, dynamic>;
      expect(observation['raw_text'], contains('2024'));
      expect(observation['raw_text'], contains('06'));
      expect(observation['raw_text'], contains('15'));
      expect(observation['blocks'], isNotEmpty);
      final cancelled = engine.recognize(
        jsonEncode({
          'attempt_id': 'cancelled',
          'image_sha256': sha256.convert(bytes).toString(),
        }),
        bytes,
      );
      engine.cancel();
      expect(jsonDecode(await cancelled), contains('Cancelled'));
      final afterCancellation = jsonDecode(
        await engine.recognize(
          jsonEncode({
            'attempt_id': 'after-cancellation',
            'image_sha256': sha256.convert(bytes).toString(),
          }),
          bytes,
        ),
      ) as Map<String, dynamic>;
      expect(afterCancellation, contains('Recognized'));
      expect(
        (afterCancellation['Recognized'] as Map<String, dynamic>)['identity'],
        containsPair('attempt_id', 'after-cancellation'),
      );
      for (final fixture in [
        'chinese',
        'japanese',
        'rotated',
        'vertical',
        'reprint',
      ]) {
        final fixtureBytes = await File(
          'test/fixtures/publication_ocr/$fixture.png',
        ).readAsBytes();
        final watch = Stopwatch()..start();
        final fixtureResult = jsonDecode(
          await engine.recognize(
            jsonEncode({
              'task_id': 'test',
              'attempt_id': fixture,
              'comic_id': 'sample',
              'source_revision': 'synthetic',
              'page': {'ordinal': 0, 'location': '$fixture.png'},
              'image_sha256': sha256.convert(fixtureBytes).toString(),
            }),
            fixtureBytes,
          ),
        ) as Map<String, dynamic>;
        // ignore: avoid_print
        print(
          '$fixture: ${jsonEncode({'milliseconds': watch.elapsedMilliseconds, 'stages_us': engine.lastTimings, 'process_rss_bytes': ProcessInfo.currentRss, 'result': fixtureResult})}',
        );
        expect(fixtureResult, contains('Recognized'), reason: fixture);
        final text =
            (fixtureResult['Recognized'] as Map<String, dynamic>)['raw_text']
                as String;
        expect(text, isNotEmpty, reason: fixture);
        if (fixture == 'vertical') expect(text, contains('二〇二三年八月十二日'));
        if (fixture == 'reprint') {
          expect(text, contains('再版'));
          expect(text, contains('2024'));
        }
        for (final dynamic block
            in (fixtureResult['Recognized'] as Map<String, dynamic>)['blocks']
                as List) {
          final region = block['region'] as Map<String, dynamic>;
          expect(region['left'] as num, greaterThanOrEqualTo(0));
          expect(region['top'] as num, greaterThanOrEqualTo(0));
          expect(
            region['right'] as num,
            lessThanOrEqualTo(
              (fixtureResult['Recognized']
                      as Map<String, dynamic>)['input_width']
                  as num,
            ),
          );
          expect(
            region['bottom'] as num,
            lessThanOrEqualTo(
              (fixtureResult['Recognized']
                      as Map<String, dynamic>)['input_height']
                  as num,
            ),
          );
        }

        if (fixture == 'chinese') expect(text, contains('2024'));
        if (fixture == 'japanese' ||
            fixture == 'rotated' ||
            fixture == 'reprint') {
          expect(text, contains('2023'));
        }
      }
      final pendingAtDispose = engine.recognize(
        jsonEncode({
          'attempt_id': 'dispose-active',
          'image_sha256': sha256.convert(bytes).toString(),
        }),
        bytes,
      );
      await engine.dispose();
      expect(jsonDecode(await pendingAtDispose), contains('Cancelled'));
      expect(jsonDecode(await engine.availabilityJson()), contains('Failed'));
    },
    skip: source.isEmpty,
    timeout: const Timeout(Duration(minutes: 6)),
  );
}
