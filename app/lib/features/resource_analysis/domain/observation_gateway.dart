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

abstract interface class ObservationGateway {
  Future<List<MediaObservation>> query({required bool showR18, String? libraryId});
  Future<MediaCheckSummary> checkLibrary(String libraryId);
  Future<StorageAccountingSummary> storageAccounting({required bool showR18, String? libraryId});
  Future<List<InventoryRow>> inventory({required bool showR18, String? libraryId});
}