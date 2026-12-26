import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/src/rust/api/author.dart';
import 'package:eromi/src/rust/api/chip_catalog.dart';
import 'package:eromi/src/rust/api/comic.dart';
import 'package:eromi/src/rust/api/init.dart';
import 'package:eromi/src/rust/api/metadata_backup.dart';
import 'package:eromi/src/rust/api/reader.dart';
import 'package:eromi/src/rust/api/reading_activity.dart';
import 'package:eromi/src/rust/api/resource_analysis.dart';
import 'package:eromi/src/rust/api/resource_verification.dart';
import 'package:path/path.dart' as p;

import 'frb_wire_harness.dart';

/// FRB 线缝冒烟：只验证 Dart ↔ Rust 调用链可通（初始化、sync / async、错误 DTO），
/// 业务行为以 `cargo test` 为准（ADR-0018）。
void main() {
  setUpAll(initRustLibForWireTest);

  test(
    'chip identities and aliases round-trip through generated bindings',
    () async {
      final directory = Directory.systemTemp.createTempSync('frb_wire_chips_');
      initDbFrb(appDataDir: directory.path, dbFileName: 'chips');
      Future<dynamic> request(Map<String, dynamic> data) async {
        final response = jsonDecode(
          await chipCatalogRequestFrb(
            requestJson: jsonEncode({'version': 1, 'request': data}),
          ),
        ) as Map<String, dynamic>;
        expect(response['version'], 1);
        return response['result'];
      }

      final catalogs =
          await request({'operation': 'ListCatalogs'}) as List<dynamic>;
      expect(catalogs.map((dynamic c) => c['semantic']), [
        'Character',
        'Parody',
        'Tag',
      ]);
      final tag = catalogs.last as Map<String, dynamic>;
      final chip = await request({
        'operation': 'CreateChip',
        'catalog_id': tag['id'],
        'name': 'Wire label',
        'description': 'Wire description',
        'aliases': [
          {'name': 'Wire alias'},
        ],
      }) as Map<String, dynamic>;
      expect(chip['catalog_id'], tag['id']);
      expect(chip['aliases'], [
        {'name': 'Wire alias'},
      ]);
      final updateResult = await request({
        'operation': 'UpdateChip',
        'id': chip['id'],
        'name': 'Renamed wire label',
        'description': chip['description'],
        'aliases': chip['aliases'],
      });
      expect(updateResult, isNull);
      final persisted = await request({
        'operation': 'ListChips',
        'catalog_id': tag['id'],
      }) as List<dynamic>;
      final updated = persisted.single as Map<String, dynamic>;
      expect(updated['id'], chip['id']);
      expect(updated['name'], 'Renamed wire label');
      expect(updated['description'], chip['description']);
      expect(updated['aliases'], [
        {'name': 'Wire alias'},
        {'name': 'Wire label'},
      ]);
    },
  );

  test('sync call returns comic ids matching the shared Rust vectors', () {
    final File vectors = File(
      p.join('..', 'core', 'tests', 'fixtures', 'comic_id_vectors.json'),
    );
    final List<dynamic> cases =
        (jsonDecode(vectors.readAsStringSync())
                as Map<String, dynamic>)['cases']
            as List<dynamic>;

    for (final dynamic entry in cases) {
      final Map<String, dynamic> vector = entry as Map<String, dynamic>;
      expect(
        comicIdFromPathFrb(rawPath: vector['raw'] as String),
        vector['expected_comic_id'],
        reason: vector['description'] as String,
      );
    }
  });

  test(
    'async call round-trips against a freshly initialised database',
    () async {
      final Directory appDataDir = Directory.systemTemp.createTempSync(
        'frb_wire_',
      );
      initDbFrb(appDataDir: appDataDir.path, dbFileName: 'frb_wire');

      expect(await countAllComicsFrb(), 0);
      expect(await queryMediaObservationsFrb(), isEmpty);
      final accounting = await queryStorageAccountingFrb();
      expect(accounting.catalogEntryCount.toInt(), 0);
      expect(accounting.resourceCount.toInt(), 0);
      expect(await queryInventoryFrb(), isEmpty);
      expect(await queryReconciliationFindingsFrb(), isEmpty);
      await expectLater(
        verifyComicResourceFrb(
          comicId: 'wire-missing-resource',
          mode: ResourceVerificationModeDto.strict,
        ),
        throwsA(isA<HentaiErrorDto>()),
      );
      final AuthorIdentityFrbDto author = await addAuthorFrb(
        name: 'Wire Author',
      );
      await renameAuthorByIdFrb(authorId: author.id, newName: 'Wire Renamed');
      final renamed = (await listAllAuthorsFrb()).single;
      expect(renamed.id, author.id);
      expect(renamed.name, 'Wire Renamed');
      await recordReadingActivityFrb(
        currentDate: '2026-12-24',
        segments: [
          ReadingDurationSegmentDto(localDate: '2026-12-24', durationMs: 10000),
        ],
      );
      final activity = await watchReadingActivityStatsFrb().first;
      expect(activity.todayDurationMs.toInt(), 10000);
      expect(activity.totalDurationMs.toInt(), 10000);
      final AuthorImageRefFrbDto image = await resolveAuthorImageFrb(
        authorId: author.id,
      );
      expect(image.avatarSource, AuthorImageSourceFrb.none);
      expect(image.backgroundSource, AuthorImageSourceFrb.none);
    },
  );

  test('schema v2 export includes the built-in classification dictionary', () {
    final Directory appDataDir = Directory.systemTemp.createTempSync(
      'frb_wire_export_',
    );
    initDbFrb(appDataDir: appDataDir.path, dbFileName: 'frb_wire_export');

    final List<int> bytes = exportComicMetadataFrb(
      options: const ExportComicMetadataOptionsDto(includeOrphanFacets: false),
    );
    final Map<String, dynamic> payload =
        jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    expect(payload['schema_version'], 2);
    final archive = payload['classifications'] as Map<String, dynamic>;
    final dictionary = archive['dictionary'] as Map<String, dynamic>;
    final catalogs = dictionary['catalogs'] as List<dynamic>;
    expect(catalogs.map((dynamic item) => item['semantic']), [
      'Character',
      'Parody',
      'Tag',
    ]);
    expect(archive['locks'], isEmpty);
    expect(payload['comics'], isA<List<dynamic>>());
    expect(payload['comics'], isEmpty);
  });

  test('Rust errors cross the wire as HentaiErrorDto', () {
    expect(
      () => initDbFrb(appDataDir: '', dbFileName: 'frb_wire'),
      throwsA(
        isA<HentaiErrorDto>().having(
          (HentaiErrorDto error) => error.code,
          'code',
          'Validation',
        ),
      ),
    );
  });

  test(
    'Reader session errors cross the wire while prefetch stays best effort',
    () async {
      const comicId = 'wire-missing-reader-session';
      final missingSession = throwsA(
        isA<HentaiErrorDto>().having(
          (error) => error.code,
          'code',
          'ReaderSessionNotOpen',
        ),
      );
      await expectLater(loadPageListFrb(comicId: comicId), missingSession);
      await expectLater(
        loadPageBytesFrb(comicId: comicId, pageIndex: 0),
        missingSession,
      );
      await expectLater(
        loadReaderPageFrb(comicId: comicId, pageIndex: 0),
        missingSession,
      );
      await prefetchReaderPagesFrb(
        comicId: comicId,
        pageIndexes: [0],
        generation: BigInt.one,
      );
    },
  );
}
