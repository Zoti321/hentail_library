import 'package:hentai_library/features/series/domain/series_page_reorder.dart';
import 'package:test/test.dart';

void main() {
  group('spliceSeriesPageReorder', () {
    test('reorders within page and preserves outside', () {
      final List<String>? next = spliceSeriesPageReorder(
        fullOrderedIds: <String>['a', 'b', 'c', 'd', 'e', 'f'],
        pageStart: 2,
        pageItems: <String>['c', 'd', 'e'],
        oldIndex: 0,
        newIndex: 3,
      );
      expect(next, <String>['a', 'b', 'd', 'e', 'c', 'f']);
    });

    test('rejects stale order, duplicates and invalid moves', () {
      for (final (List<String> ids, int from, int to) in [
        (['b', 'a'], 0, 2),
        (['a', 'a'], 0, 2),
        (['a', 'b'], -1, 2),
        (['a', 'b'], 1, 3),
      ]) {
        expect(
          spliceSeriesPageReorder(
            fullOrderedIds: ['a', 'b', 'c'],
            pageStart: 0,
            pageItems: ids,
            oldIndex: from,
            newIndex: to,
          ),
          isNull,
        );
      }
    });

    test('returns null when page set mismatches', () {
      final List<String>? next = spliceSeriesPageReorder(
        fullOrderedIds: <String>['a', 'b', 'c'],
        pageStart: 0,
        pageItems: <String>['a', 'x'],
        oldIndex: 0,
        newIndex: 2,
      );
      expect(next, isNull);
    });

    test('returns null when pageStart out of range', () {
      expect(
        spliceSeriesPageReorder(
          fullOrderedIds: <String>['a', 'b'],
          pageStart: 2,
          pageItems: <String>['a'],
          oldIndex: 0,
          newIndex: 1,
        ),
        isNull,
      );
    });
  });
}
