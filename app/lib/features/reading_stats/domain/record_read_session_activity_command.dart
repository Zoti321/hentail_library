import 'package:eromi/features/reading_stats/domain/reading_duration_segment.dart';
export 'package:eromi/features/reading_stats/domain/reading_duration_segment.dart';

typedef RecordReadSessionActivityCommand = Future<void> Function({
  required List<ReadingDurationSegment> segments,
});
