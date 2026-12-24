/// A measured foreground interval attributed to a device-local calendar date.
class ReadingDurationSegment {
  const ReadingDurationSegment({
    required this.localDate,
    required this.duration,
  });

  final String localDate;
  final Duration duration;
}
