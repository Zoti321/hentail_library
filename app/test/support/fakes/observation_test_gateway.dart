import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';

class ObservationTestGateway implements ObservationGateway {
  ObservationTestGateway({
    this.rows = const <MediaObservation>[],
    this.summary,
    this.accounting = const StorageAccountingSummary(
      catalogEntryCount: 11,
      resourceCount: 9,
      fileCount: 14,
      imagePageCount: 40,
      resourceTotalSizeKnown: 2048,
      resourceTotalSizeUnknownCount: 1,
    ),
    this.inventoryRows = const <InventoryRow>[],
    this.findings = const <ReconciliationFinding>[],
    this.volumes = const <String, VolumeSpace>{},
    this.libraryAccounting = const <String, StorageAccountingSummary>{},
  });

  List<MediaObservation> rows;
  MediaCheckSummary? summary;
  StorageAccountingSummary accounting;
  List<InventoryRow> inventoryRows;
  List<ReconciliationFinding> findings;
  Map<String, VolumeSpace> volumes;
  Map<String, StorageAccountingSummary> libraryAccounting;
  final List<String> checkedLibraries = <String>[];

  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async {
    checkedLibraries.add(libraryId);
    return summary ??
        MediaCheckSummary(
          libraryId: libraryId,
          checkedCount: rows.length,
          lastCheckedAt: 1_700_000_000_000,
        );
  }

  @override
  Future<List<MediaObservation>> query({
    required bool showR18,
    String? libraryId,
  }) async {
    return rows
        .where(
          (MediaObservation row) =>
              libraryId == null || row.libraryId == libraryId,
        )
        .toList(growable: false);
  }

  @override
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  }) async => libraryAccounting[libraryId] ?? accounting;

  @override
  Future<List<InventoryRow>> inventory({
    required bool showR18,
    String? libraryId,
  }) async => inventoryRows;

  @override
  Future<List<ReconciliationFinding>> reconciliationFindings({
    required bool showR18,
    String? libraryId,
  }) async {
    return findings
        .where(
          (ReconciliationFinding row) =>
              libraryId == null || row.libraryId == libraryId,
        )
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
