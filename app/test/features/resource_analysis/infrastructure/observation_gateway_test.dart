import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:test/test.dart';

class FakeObservationGateway implements ObservationGateway {
  FakeObservationGateway({
    this.rows = const [],
    this.summary,
    this.accounting,
    this.inventoryRows = const [],
    this.findings = const [],
    this.volumes = const <String, VolumeSpace>{},
  });

  final List<MediaObservation> rows;
  final MediaCheckSummary? summary;
  final StorageAccountingSummary? accounting;
  final List<InventoryRow> inventoryRows;
  final List<ReconciliationFinding> findings;
  final Map<String, VolumeSpace> volumes;

  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async {
    return summary ??
        MediaCheckSummary(libraryId: libraryId, checkedCount: rows.length, lastCheckedAt: 1);
  }

  @override
  Future<List<MediaObservation>> query({required bool showR18, String? libraryId}) async {
    return rows
        .where((row) => libraryId == null || row.libraryId == libraryId)
        .toList(growable: false);
  }

  @override
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  }) async {
    return accounting ??
        const StorageAccountingSummary(
          catalogEntryCount: 3,
          resourceCount: 2,
          fileCount: 4,
          imagePageCount: 12,
          resourceTotalSizeKnown: 100,
          resourceTotalSizeUnknownCount: 1,
        );
  }

  @override
  Future<List<InventoryRow>> inventory({required bool showR18, String? libraryId}) async {
    return inventoryRows;
  }

  @override
  Future<List<ReconciliationFinding>> reconciliationFindings({
    required bool showR18,
    String? libraryId,
  }) async {
    return findings
        .where((row) => libraryId == null || row.libraryId == libraryId)
        .toList(growable: false);
  }

  @override
  Future<VolumeSpace> volumeSpace(String path) async {
    final VolumeSpace? space = volumes[path];
    if (space == null) {
      throw StateError('no volume for $path');
    }
    return space;
  }
}

void main() {
  test('fake gateway returns cache without touching FRB', () async {
    final gateway = FakeObservationGateway(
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
    final rows = await gateway.query(showR18: true, libraryId: 'lib');
    expect(rows, hasLength(1));
    expect(rows.single.lastCheckedAt, 42);
  });

  test('fake gateway exposes four distinct accounting counts', () async {
    final gateway = FakeObservationGateway();
    final summary = await gateway.storageAccounting(showR18: true);
    expect(summary.catalogEntryCount, isNot(equals(summary.resourceCount)));
    expect(summary.resourceCount, isNot(equals(summary.fileCount)));
    expect(summary.fileCount, isNot(equals(summary.imagePageCount)));
  });

  test('fake gateway distinguishes unchecked from checked-missing findings', () async {
    final gateway = FakeObservationGateway(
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
    final rows = await gateway.reconciliationFindings(showR18: true, libraryId: 'lib');
    expect(rows.map((f) => f.kind), containsAll([
      ReconciliationFindingKind.unchecked,
      ReconciliationFindingKind.missingResource,
    ]));
  });
}