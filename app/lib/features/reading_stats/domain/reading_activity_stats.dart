/// Duration-only reading statistics; no per-Comic completion inference.
class ReadingActivityStats {
  const ReadingActivityStats({
    required this.totalDuration,
    this.todayDuration = Duration.zero,
    this.todayDate,
    this.upgradeDate,
  });

  static const ReadingActivityStats empty = ReadingActivityStats(
    totalDuration: Duration.zero,
  );

  final Duration totalDuration;
  final Duration todayDuration;
  final String? todayDate;
  final String? upgradeDate;

  bool get showUpgradeNotice => upgradeDate != null && upgradeDate == todayDate;
}
