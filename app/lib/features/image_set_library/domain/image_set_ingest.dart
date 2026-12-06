/// Image set archive ingest session (ADR-0079 §19). State strings mirror Core: `in_progress` / `completed`.
class ImageSetIngestSession {
  const ImageSetIngestSession({
    required this.sessionId,
    required this.libraryId,
    required this.sourceRelativePath,
    required this.targetImageSetId,
    required this.state,
    required this.sourceRetired,
  });

  final String sessionId;
  final String libraryId;
  final String sourceRelativePath;
  final String targetImageSetId;
  final String state;
  final bool sourceRetired;

  bool get isCompleted => state == 'completed';
}

class ImageSetIngestReportLine {
  const ImageSetIngestReportLine({
    required this.name,
    required this.outcome,
    this.imageSetImageId,
  });

  final String name;

  /// Core outcome: `extracted`, `already_present`, `skipped_collision`, `skipped_non_image`, `blocked_by_trash`.
  final String outcome;
  final String? imageSetImageId;
}

class ImageSetIngestReport {
  const ImageSetIngestReport({required this.sessionId, required this.lines});

  final String sessionId;
  final List<ImageSetIngestReportLine> lines;
}

abstract class ImageSetIngestPort {
  /// Unclassified archive paths (relative to the Library root) eligible for ingest.
  Future<List<String>> listSourceArchives({required String libraryId});

  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  });

  Future<ImageSetIngestReport> run({
    required String libraryId,
    required String sessionId,
  });

  Future<ImageSetIngestSession> complete({
    required String libraryId,
    required String sessionId,
  });

  Future<ImageSetIngestSession> retireSource({
    required String libraryId,
    required String sessionId,
    required bool confirm,
  });

  /// Sessions still `in_progress` for the library (resumable).
  Future<List<ImageSetIngestSession>> listOpenSessions({
    required String libraryId,
  });

  /// Requests cancel of a running ingest; it takes effect at the next member boundary (ADR-0079 §23).
  Future<ImageSetIngestSession> cancel({
    required String libraryId,
    required String sessionId,
  });
}
