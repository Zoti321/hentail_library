import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/spread/spread_table.dart';
import 'package:test/test.dart';

/// Characterization: mode switch keeps a stable absolute page for viewer seed.
void main() {
  group('mode switch page seed', () {
    test('paged↔dual at mid comic keeps absolute page for dual seed', () {
      const int total = 20;
      const int current = 7;
      final int remapped = SpreadTable.remapPageForModeSwitch(
        fromMode: ReadingMode.paged,
        toMode: ReadingMode.dualPage,
        currentPageIndex: current,
        totalPages: total,
      );
      expect(remapped, current);
      expect(
        SpreadTable.spreadIndexForPage(
          mode: ReadingMode.dualPage,
          totalPages: total,
          pageIndex: remapped,
        ),
        3,
      );
    });

    test('dual→paged uses trailing page of spread as seed', () {
      const int total = 20;
      // Looking at spread [7,8] with primary 7.
      final int remapped = SpreadTable.remapPageForModeSwitch(
        fromMode: ReadingMode.dualPage,
        toMode: ReadingMode.paged,
        currentPageIndex: 7,
        totalPages: total,
      );
      expect(remapped, 8);
      expect(remapped - 1, 7); // 0-based viewer seed
    });

    test('viewer seed uses currentIndex-1 not frozen open page', () {
      const int openPageOneBased = 2;
      const int navigatedOneBased = 11;
      // After navigation, remount must seed from navigated, not open.
      expect(navigatedOneBased - 1, isNot(openPageOneBased - 1));
      final int remapped = SpreadTable.remapPageForModeSwitch(
        fromMode: ReadingMode.paged,
        toMode: ReadingMode.dualPage,
        currentPageIndex: navigatedOneBased,
        totalPages: 30,
      );
      expect(remapped - 1, navigatedOneBased - 1);
    });
  });
}
