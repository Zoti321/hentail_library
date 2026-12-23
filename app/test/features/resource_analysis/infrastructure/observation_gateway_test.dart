import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:test/test.dart';

class _FakeObservationGateway implements ObservationGateway {
  _FakeObservationGateway({this.rows = const [], this.findings = const []});

  final List<MediaObservation> rows;
  final List<ReconciliationFinding> findings;

  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async {
    return MediaCheckSummary(
      libraryId: libraryId,
      checkedCount: rows.length,
      lastCheckedAt: 1,
    );
  }

  @override
  Future<List<MediaObservation>> query({String? libraryId}) async {
    return rows
        .where((row) => libraryId == null || row.libraryId == libraryId)
        .toList(growable: false);
  }

  @override
  Future<StorageAccountingSummary> storageAccounting({
    String? libraryId,
  }) async {
    return const StorageAccountingSummary(
      catalogEntryCount: 3,
      resourceCount: 2,
      fileCount: 4,
      imagePageCount: 12,
      resourceTotalSizeKnown: 100,
      resourceTotalSizeUnknownCount: 1,
    );
  }

  @override
  Future<List<InventoryRow>> inventory({String? libraryId}) async {
    return const <InventoryRow>[];
  }

  @override
  Future<List<ReconciliationFinding>> reconciliationFindings({
    String? libraryId,
  }) async {
    return findings
        .where((row) => libraryId == null || row.libraryId == libraryId)
        .toList(growable: false);
  }

  @override
  Future<VolumeSpace> volumeSpace(String path) async {
    throw StateError('no volume for $path');
  }
}

void main() {
  test('fake gateway returns cache without touching FRB', () async {
    final gateway = _FakeObservationGateway(
      rows: [
        MediaObservation(
          resourceKey: 'comic:abc',
          libraryId: 'lib',
          resourceKind: 'comic',
          accessibility: MediaObservationAccessibility.accessible,
          lastCheckedAt: 42,
          comicId: 'abc',
        ),
      ],
    );
    final rows = await gateway.query(libraryId: 'lib');
    expect(rows, hasLength(1));
    expect(rows.single.lastCheckedAt, 42);
  });

  test('fake gateway exposes four distinct accounting counts', () async {
    final gateway = _FakeObservationGateway();
    final summary = await gateway.storageAccounting();
    expect(summary.catalogEntryCount, isNot(equals(summary.resourceCount)));
    expect(summary.resourceCount, isNot(equals(summary.fileCount)));
    expect(summary.fileCount, isNot(equals(summary.imagePageCount)));
  });

  test(
    'fake gateway distinguishes unchecked from checked-missing findings',
    () async {
      final gateway = _FakeObservationGateway(
        findings: [
          const ReconciliationFinding(
            kind: ReconciliationFindingKind.unchecked,
            libraryId: 'lib',
            resourceKey: 'comic:a',
            resourceKind: 'comic',
            catalogEntryId: 'a',
          ),
          const ReconciliationFinding(
            kind: ReconciliationFindingKind.missingResource,
            libraryId: 'lib',
            resourceKey: 'comic:b',
            resourceKind: 'comic',
            catalogEntryId: 'b',
            accessibility: MediaObservationAccessibility.pathMissing,
          ),
        ],
      );
      final rows = await gateway.reconciliationFindings(libraryId: 'lib');
      expect(
        rows.map((f) => f.kind),
        containsAll([
          ReconciliationFindingKind.unchecked,
          ReconciliationFindingKind.missingResource,
        ]),
      );
    },
  );
}
