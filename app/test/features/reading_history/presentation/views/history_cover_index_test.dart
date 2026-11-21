import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/reading_history/presentation/models/history_card_item.dart';
import 'package:hentai_library/features/reading_history/presentation/views/history_page.dart';

void main() {
  test('historyCoverIndexByComicId uses feed-global monotonic indices', () {
    final List<HistoryCardItem> items = <HistoryCardItem>[
      historyCardItem(
        id: 'comic:a',
        title: 'A',
        lastReadTime: DateTime.fromMillisecondsSinceEpoch(3),
        coverComicId: 'a',
        comicId: 'a',
        pageIndex: 1,
      ),
      historyCardItem(
        id: 'comic:b',
        title: 'B',
        lastReadTime: DateTime.fromMillisecondsSinceEpoch(2),
        coverComicId: 'b',
        comicId: 'b',
        pageIndex: 1,
      ),
      historyCardItem(
        id: 'comic:c',
        title: 'C',
        lastReadTime: DateTime.fromMillisecondsSinceEpoch(1),
        coverComicId: 'c',
        comicId: 'c',
        pageIndex: 1,
      ),
    ];

    final Map<String, int> indexById = historyCoverIndexByComicId(items);
    expect(indexById, <String, int>{'a': 0, 'b': 1, 'c': 2});
  });
}
