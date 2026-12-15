import 'dart:typed_data';

class RecognitionCandidate {
  const RecognitionCandidate({
    required this.index,
    required this.date,
    required this.text,
    required this.status,
  });
  final int index;
  final String? date;
  final String text;
  final String status;
}

class RecognitionEvidence {
  const RecognitionEvidence({
    required this.page,
    required this.text,
    required this.regions,
  });
  final int page;
  final String text;

  /// Source-image pixel coordinates, after applying the recorded transform.
  final List<({double left, double top, double right, double bottom})> regions;
}

class RecognitionEntry {
  const RecognitionEntry({
    required this.comicId,
    required this.path,
    required this.attempt,
    required this.outcome,
    required this.oldDate,
    required this.locked,
    required this.candidates,
    required this.evidence,
    required this.errors,
    required this.safeCandidate,
    this.reviewedDate,
    this.unresolvedReason,
  });
  final String comicId;
  final String path;
  final int attempt;
  final String outcome;
  final String? oldDate;
  final bool locked;
  final List<RecognitionCandidate> candidates;
  final List<RecognitionEvidence> evidence;
  final List<String> errors;
  final int? safeCandidate;

  /// Date selected or corrected by the latest human/automatic review decision.
  /// This is separate from the immutable machine candidates and old snapshot.
  final String? reviewedDate;
  final String? unresolvedReason;
  bool get safeToAccept =>
      outcome == 'ReviewNeeded' &&
      oldDate == null &&
      !locked &&
      safeCandidate != null;
  bool get needsOverwrite => oldDate != null || locked;
}

class RecognitionReport {
  const RecognitionReport({
    required this.id,
    required this.libraryId,
    required this.state,
    required this.entries,
  });
  final String id;
  final String libraryId;
  final String state;

  /// Complete immutable history. UI selects the newest attempt per Comic.
  final List<RecognitionEntry> entries;
  List<RecognitionEntry> get latestEntries {
    final latest = <String, RecognitionEntry>{};
    for (final entry in entries) {
      final previous = latest[entry.comicId];
      if (previous == null || previous.attempt < entry.attempt) {
        latest[entry.comicId] = entry;
      }
    }
    return latest.values.toList(growable: false);
  }
}

class RecognitionReview {
  const RecognitionReview({
    required this.entry,
    this.candidate,
    this.correctedDate,
    this.reject = false,
    this.overwrite = false,
  });
  final RecognitionEntry entry;
  final int? candidate;
  final String? correctedDate;
  final bool reject;
  final bool overwrite;
}

abstract interface class PublicationRecognitionGateway {
  Future<({String libraryId, bool supported})> scopeForComic(String comicId);
  Future<bool> ready();
  Future<void> prepare();
  Future<List<RecognitionReport>> reports();
  Future<RecognitionReport> start({
    required String libraryId,
    List<String>? comicIds,
    required int trailingPages,
    required bool requireConfirmation,
  });
  Stream<RecognitionReport> run(RecognitionReport report);
  Future<RecognitionReport> refresh(String id);
  Future<void> cancel(String id);
  Future<RecognitionReport> retry(String id, List<String> ids);
  Future<RecognitionReport> review(
    RecognitionReport report,
    List<RecognitionReview> decisions,
  );
  Future<Uint8List> evidence(String taskId, RecognitionEntry entry, int page);
}
