import 'package:test/test.dart';
import 'package:eromi/features/reading_stats/domain/reading_activity_stats.dart';

void main() {
  test('upgrade notice appears only on the upgrade local date', () {
    const firstDay = ReadingActivityStats(
      totalDuration: Duration(hours: 12),
      todayDate: '2026-12-24',
      upgradeDate: '2026-12-24',
    );
    const nextDay = ReadingActivityStats(
      totalDuration: Duration(hours: 12),
      todayDate: '2026-12-25',
      upgradeDate: '2026-12-24',
    );
    expect(firstDay.showUpgradeNotice, isTrue);
    expect(nextDay.showUpgradeNotice, isFalse);
    expect(ReadingActivityStats.empty.showUpgradeNotice, isFalse);
  });
}
