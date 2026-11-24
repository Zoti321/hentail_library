import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/src/rust/api/resource_analysis.dart' as rust;

MediaObservationAccessibility _mapAccessibility(rust.MediaObservationAccessibilityDto value) {
  return switch (value) {
    rust.MediaObservationAccessibilityDto.accessible => MediaObservationAccessibility.accessible,
    rust.MediaObservationAccessibilityDto.pathMissing => MediaObservationAccessibility.pathMissing,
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
  Future<List<MediaObservation>> query({required bool showR18, String? libraryId}) async {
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
}