enum MediaObservationAccessibility {
  accessible,
  pathMissing,
  permissionDenied,
  libraryRootUnreachable,
}

class MediaObservation {
  const MediaObservation({
    required this.resourceKey,
    required this.libraryId,
    required this.resourceKind,
    required this.accessibility,
    required this.lastCheckedAt,
    this.comicId,
    this.imageSetId,
    this.observedModifiedMs,
    this.observedSize,
    this.catalogModifiedMs,
    this.catalogSize,
  });

  final String resourceKey;
  final String libraryId;
  final String resourceKind;
  final String? comicId;
  final String? imageSetId;
  final MediaObservationAccessibility accessibility;
  final int? observedModifiedMs;
  final int? observedSize;
  final int? catalogModifiedMs;
  final int? catalogSize;
  final int lastCheckedAt;
}

class MediaCheckSummary {
  const MediaCheckSummary({
    required this.libraryId,
    required this.checkedCount,
    required this.lastCheckedAt,
  });

  final String libraryId;
  final int checkedCount;
  final int lastCheckedAt;
}

class StorageAccountingSummary {
  const StorageAccountingSummary({
    this.scopeLibraryId,
    required this.catalogEntryCount,
    required this.resourceCount,
    required this.fileCount,
    required this.imagePageCount,
    required this.resourceTotalSizeKnown,
    required this.resourceTotalSizeUnknownCount,
  });

  final String? scopeLibraryId;
  final int catalogEntryCount;
  final int resourceCount;
  final int fileCount;
  final int imagePageCount;
  final int resourceTotalSizeKnown;
  final int resourceTotalSizeUnknownCount;
}

/// Local filesystem volume capacity for a library root (ADR-0070).
class VolumeSpace {
  const VolumeSpace({
    required this.volumeKey,
    required this.mountPath,
    required this.totalBytes,
    required this.availableBytes,
  });

  final String volumeKey;
  final String mountPath;
  final int totalBytes;
  final int availableBytes;
}

class InventoryRow {
  const InventoryRow({
    required this.locationKey,
    required this.libraryId,
    required this.resourceKind,
    required this.resourceType,
    required this.catalogEntryIds,
    required this.fileCount,
    required this.imagePageCount,
    this.knownSize,
  });

  final String locationKey;
  final String libraryId;
  final String resourceKind;
  final String resourceType;
  final List<String> catalogEntryIds;
  final int? knownSize;
  final int fileCount;
  final int imagePageCount;
}

enum ReconciliationFindingKind {
  unchecked,
  missingResource,
  observationChanged,
  inaccessible,
}

class ReconciliationFinding {
  const ReconciliationFinding({
    required this.kind,
    required this.libraryId,
    required this.resourceKey,
    required this.resourceKind,
    required this.catalogEntryId,
    this.accessibility,
    this.catalogSize,
    this.observedSize,
    this.catalogModifiedMs,
    this.observedModifiedMs,
  });

  final ReconciliationFindingKind kind;
  final String libraryId;
  final String resourceKey;
  final String resourceKind;
  final String catalogEntryId;
  final MediaObservationAccessibility? accessibility;
  final int? catalogSize;
  final int? observedSize;
  final int? catalogModifiedMs;
  final int? observedModifiedMs;
}

abstract interface class ObservationGateway {
  Future<List<MediaObservation>> query({
    required bool showR18,
    String? libraryId,
  });
  Future<MediaCheckSummary> checkLibrary(String libraryId);
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  });
  Future<List<InventoryRow>> inventory({
    required bool showR18,
    String? libraryId,
  });
  Future<List<ReconciliationFinding>> reconciliationFindings({
    required bool showR18,
    String? libraryId,
  });

  /// Local volume capacity for [path]; throws/fails for remote URL roots.
  Future<VolumeSpace> volumeSpace(String path);
}
