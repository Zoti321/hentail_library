import 'package:eromi/l10n/app_localizations.dart';

/// Home / 摘要卡用的 Reading duration 展示文案。
String formatReadingDurationForDisplay(
  Duration duration,
  AppLocalizations l10n,
) {
  final int totalMinutes = duration.inMinutes;
  if (duration <= Duration.zero) return l10n.homeReadingDurationZero;
  if (totalMinutes < 1) return l10n.homeReadingDurationUnderMinute;
  final int hours = duration.inHours;
  final int minutes = totalMinutes.remainder(60);
  if (hours <= 0) {
    return l10n.homeReadingDurationMinutes(minutes);
  }
  if (minutes == 0) {
    return l10n.homeReadingDurationHours(hours);
  }
  return l10n.homeReadingDurationHoursMinutes(hours, minutes);
}
