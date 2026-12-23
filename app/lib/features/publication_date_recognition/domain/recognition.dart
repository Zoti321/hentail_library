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

class RecognitionWarning {
  const RecognitionWarning({required this.page, required this.detail});
  final int page;
  final String detail;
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
    this.execution = 'Complete',
    this.extraction,
    this.warnings = const [],
    this.autoApplyEligible,
    this.autoApplyBlockers = const [],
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
  final String execution;
  final String? extraction;
  final List<RecognitionWarning> warnings;
  final bool? autoApplyEligible;
  final List<String> autoApplyBlockers;
  bool get needsRetry =>
      outcome == 'Stale' ||
      execution == 'Partial' ||
      execution == 'Failed' ||
      execution == 'Pending' ||
      outcome == 'Unfinished' ||
      outcome == 'Failed';

  /// Aggregate identical dates while retaining the original index used to review.
  List<RecognitionCandidate> get distinctCandidates {
    final representatives = <String, RecognitionCandidate>{};
    for (final candidate in candidates) {
      final date = candidate.date;
      if (date == null) continue;
      representatives.putIfAbsent(date, () => candidate);
      // The selected evidence index must remain present in the review menu.
      if (candidate.index == safeCandidate) representatives[date] = candidate;
    }
    return [
      for (final candidate in candidates)
        if (candidate.date == null ||
            identical(representatives[candidate.date], candidate))
          candidate,
    ];
  }

  bool get safeToAccept =>
      (autoApplyEligible ?? (warnings.isEmpty && errors.isEmpty)) &&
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
    this.processedPages,
  });
  final String id;
  final String libraryId;
  final String state;

  /// Transient accepted OCR responses in this run; never inferred from history.
  final int? processedPages;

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

/// Optional byte progress for explicit model setup; ordinary gateway fakes need
/// only implement the workflow contract.
abstract interface class PublicationModelPreparation {
  Future<void> prepareWithProgress(
    void Function(int received, int? total) onProgress,
  );
}

/// Optional cancellation of explicit model setup, independent of a report task.
abstract interface class PublicationModelPreparationCancellation {
  void cancelPreparation();
}
