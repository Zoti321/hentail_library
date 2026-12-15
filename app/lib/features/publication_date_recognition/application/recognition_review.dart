import '../domain/recognition.dart';

/// Bulk acceptance cannot authorize existing or locked metadata replacement.
List<RecognitionReview> safeRecognitionReviews(
  RecognitionReport report,
  Set<String> selected,
) => [
  for (final entry in report.latestEntries)
    if (selected.contains(entry.comicId) && entry.safeToAccept)
      RecognitionReview(entry: entry, candidate: entry.safeCandidate),
];

bool validRecognitionPageCount(String value) =>
    RegExp(r'^[1-9][0-9]*$').hasMatch(value) && int.tryParse(value) != null;

bool validRecognitionCorrection(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
  final date = DateTime.tryParse('${value}T00:00:00Z');
  return date != null &&
      date.millisecondsSinceEpoch >= 0 &&
      date.toIso8601String().startsWith(value);
}
