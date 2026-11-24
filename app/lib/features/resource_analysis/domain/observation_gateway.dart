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

abstract interface class ObservationGateway {
  Future<List<MediaObservation>> query({required bool showR18, String? libraryId});
  Future<MediaCheckSummary> checkLibrary(String libraryId);
}