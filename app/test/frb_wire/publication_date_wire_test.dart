import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/src/rust/api/comic.dart' show initDbFrb;
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';

import 'frb_wire_harness.dart';

void main() {
  setUpAll(initRustLibForWireTest);
  test('recognition report and completion stream cross the wire', () async {
    final directory = Directory.systemTemp.createTempSync('frb_wire_ocr_');
    initDbFrb(appDataDir: directory.path, dbFileName: 'wire');
    final library = createLocalLibraryFrb(rootPath: directory.path);
    final config = jsonEncode({
      'request_id': 'wire-request',
      'library_id': library.libraryId,
      'comic_ids': <String>[],
      'trailing_pages': 10,
      'require_confirmation': true,
    });
    final report = jsonDecode(
      await startPublicationDateRecognitionFrb(configJson: config),
    ) as Map<String, dynamic>;
    expect(report['state'], 'Pending');
    expect(report['entries'], isEmpty);
    final events = await runPublicationDateRecognitionFrb(
      taskId: 'wire-request',
      availabilityJson: jsonEncode({
        'Ready': {
          'backend': 'wire-test',
          'backend_version': '1',
          'model': null,
          'model_version': null,
          'model_sha256': null,
        },
      }),
    ).toList();
    expect(events, hasLength(1));
    expect(events.single.requestJson, isNull);
    expect(events.single.imageBytes, isEmpty);
    expect(
      (jsonDecode(events.single.reportJson!) as Map<String, dynamic>)['state'],
      'Complete',
    );
    expect(await listPublicationDateReportsFrb(), hasLength(1));
    final reopened = jsonDecode(
      await publicationDateReportFrb(taskId: 'wire-request'),
    ) as Map<String, dynamic>;
    expect(reopened['task_id'], 'wire-request');
  });
}
