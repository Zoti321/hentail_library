import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/src/rust/api/resource_analysis.dart' as rust;

MediaObservationAccessibility _mapAccessibility(
  rust.MediaObservationAccessibilityDto value,
) {
  return switch (value) {
    rust.MediaObservationAccessibilityDto.accessible =>
      MediaObservationAccessibility.accessible,
    rust.MediaObservationAccessibilityDto.pathMissing =>
      MediaObservationAccessibility.pathMissing,
    rust.MediaObservationAccessibilityDto.permissionDenied =>
      MediaObservationAccessibility.permissionDenied,
    rust.MediaObservationAccessibilityDto.libraryRootUnreachable =>
      MediaObservationAccessibility.libraryRootUnreachable,
  };
}

class ObservationFrbGateway implements ObservationGateway {
  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async {
    final summary = await rust.checkLibraryResourcesFrb(libraryId: libraryId);
    return MediaCheckSummary(
      libraryId: summary.libraryId,
      checkedCount: summary.checkedCount.toInt(),
      lastCheckedAt: summary.lastCheckedAt.toInt(),
    );
  }

  @override
  Future<List<MediaObservation>> query({
    required bool showR18,
    String? libraryId,
  }) async {
    final rows = await rust.queryMediaObservationsFrb(
      showR18: showR18,
      libraryId: libraryId,
    );
    return rows
        .map(
          (row) => MediaObservation(
            resourceKey: row.resourceKey,
            libraryId: row.libraryId,
            resourceKind: row.resourceKind,
            comicId: row.comicId,
            imageSetId: row.imageSetId,
            accessibility: _mapAccessibility(row.accessibility),
            observedModifiedMs: row.observedModifiedMs?.toInt(),
            observedSize: row.observedSize?.toInt(),
            catalogModifiedMs: row.catalogModifiedMs?.toInt(),
            catalogSize: row.catalogSize?.toInt(),
            lastCheckedAt: row.lastCheckedAt.toInt(),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  }) async {
    final summary = await rust.queryStorageAccountingFrb(
      showR18: showR18,
      libraryId: libraryId,
    );
    return StorageAccountingSummary(
      scopeLibraryId: summary.scopeLibraryId,
      catalogEntryCount: summary.catalogEntryCount.toInt(),
      resourceCount: summary.resourceCount.toInt(),
      fileCount: summary.fileCount.toInt(),
      imagePageCount: summary.imagePageCount.toInt(),
      resourceTotalSizeKnown: summary.resourceTotalSizeKnown.toInt(),
      resourceTotalSizeUnknownCount: summary.resourceTotalSizeUnknownCount
          .toInt(),
    );
  }

  @override
  Future<List<InventoryRow>> inventory({
    required bool showR18,
    String? libraryId,
  }) async {
    final rows = await rust.queryInventoryFrb(
      showR18: showR18,
      libraryId: libraryId,
    );
    return rows
        .map(
          (row) => InventoryRow(
            locationKey: row.locationKey,
            libraryId: row.libraryId,
            resourceKind: row.resourceKind,
            resourceType: row.resourceType,
            catalogEntryIds: row.catalogEntryIds,
            knownSize: row.knownSize?.toInt(),
            fileCount: row.fileCount.toInt(),
            imagePageCount: row.imagePageCount.toInt(),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<ReconciliationFinding>> reconciliationFindings({
    required bool showR18,
    String? libraryId,
  }) async {
    final rows = await rust.queryReconciliationFindingsFrb(
      showR18: showR18,
      libraryId: libraryId,
    );
    return rows
        .map(
          (row) => ReconciliationFinding(
            kind: _mapFindingKind(row.kind),
            libraryId: row.libraryId,
            resourceKey: row.resourceKey,
            resourceKind: row.resourceKind,
            catalogEntryId: row.catalogEntryId,
            accessibility: row.accessibility == null
                ? null
                : _mapAccessibility(row.accessibility!),
            catalogSize: row.catalogSize?.toInt(),
            observedSize: row.observedSize?.toInt(),
            catalogModifiedMs: row.catalogModifiedMs?.toInt(),
            observedModifiedMs: row.observedModifiedMs?.toInt(),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<VolumeSpace> volumeSpace(String path) async {
    final rust.VolumeSpaceDto row = rust.queryVolumeSpaceFrb(path: path);
    return VolumeSpace(
      volumeKey: row.volumeKey,
      mountPath: row.mountPath,
      totalBytes: row.totalBytes.toInt(),
      availableBytes: row.availableBytes.toInt(),
    );
  }
}

ReconciliationFindingKind _mapFindingKind(
  rust.ReconciliationFindingKindDto value,
) {
  return switch (value) {
    rust.ReconciliationFindingKindDto.unchecked =>
      ReconciliationFindingKind.unchecked,
    rust.ReconciliationFindingKindDto.missingResource =>
      ReconciliationFindingKind.missingResource,
    rust.ReconciliationFindingKindDto.observationChanged =>
      ReconciliationFindingKind.observationChanged,
    rust.ReconciliationFindingKindDto.inaccessible =>
      ReconciliationFindingKind.inaccessible,
  };
}
