/// A measured foreground interval attributed to a device-local calendar date.
class ReadingDurationSegment {
  const ReadingDurationSegment({
    required this.localDate,
    required this.duration,
  });

  final String localDate;
  final Duration duration;
}

/// Formats an already device-local date for the duration persistence contract.
String readingDurationLocalDate(DateTime localDate) =>
    '${localDate.year.toString().padLeft(4, '0')}-${localDate.month.toString().padLeft(2, '0')}-${localDate.day.toString().padLeft(2, '0')}';
