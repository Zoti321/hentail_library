import 'package:hentai_library/features/series/application/reorder_series_page_items_use_case.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:test/test.dart';

class _Repo implements SeriesRepository {
  List<String> ordered = <String>['a', 'b', 'c', 'd', 'e', 'f'];
  List<String>? lastWritten;
  bool reject = false;
  bool fail = false;
  int writeCalls = 0;

  @override
  Future<List<String>> listOrderedComicIds(String seriesId) async =>
      List<String>.of(ordered);

  @override
  Future<bool> setSeriesItemsOrderChecked({
    required List<String> expectedComicIds,
    required String seriesId,
    required List<String> orderedComicIds,
  }) async {
    expect(expectedComicIds, ordered);
    writeCalls += 1;
    if (reject) return false;
    if (fail) throw StateError('write failed');
    lastWritten = List<String>.of(orderedComicIds);
    ordered = List<String>.of(orderedComicIds);
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Events implements DomainEventPublisher {
  final List<DomainEvent> events = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => events.add(event);
}

void main() {
  group('ReorderSeriesPageItemsUseCase', () {
    test('splices page and persists full order', () async {
      final _Repo repo = _Repo();
      final _Events events = _Events();
      final SeriesReorderResult ok =
          await ReorderSeriesPageItemsUseCase(repository: repo, events: events)(
            seriesId: 's1',
            page: 2,
            pageSize: 3,
            pageComicIds: <String>['d', 'e', 'f'],
            oldIndex: 0,
            newIndex: 3,
          );

      expect(ok, SeriesReorderResult.changed);
      expect(repo.writeCalls, 1);
      expect(repo.lastWritten, <String>['a', 'b', 'c', 'e', 'f', 'd']);
      expect(events.events, hasLength(1));
      expect(events.events.single, isA<LibraryCatalogChanged>());
    });

    test('rejects a partial or reordered slice without overwriting concurrent edits', () async {
      final _Repo repo = _Repo();
      final _Events events = _Events();
      for (final List<String> ids in [
        ['a', 'b'],
        ['b', 'a', 'c'],
      ]) {
        await ReorderSeriesPageItemsUseCase(repository: repo, events: events)(
          seriesId: 's1',
          page: 1,
          pageSize: 3,
          pageComicIds: ids,
          oldIndex: 0,
          newIndex: 2,
        );
      }
      expect(repo.writeCalls, 0);
      expect(events.events, isEmpty);
    });
    test('only committed changes publish events', () async {
      final _Repo repo = _Repo();
      final _Events events = _Events();
      Future<SeriesReorderResult> move(int to) =>
          ReorderSeriesPageItemsUseCase(repository: repo, events: events)(
            seriesId: 's1',
            page: 1,
            pageSize: 3,
            pageComicIds: ['a', 'b', 'c'],
            oldIndex: 0,
            newIndex: to,
          );
      for (final int to in [-1, 0, 1, 4]) {
        expect(await move(to), SeriesReorderResult.unchanged);
      }
      expect(repo.writeCalls, 0);
      repo.reject = true;
      expect(await move(3), SeriesReorderResult.conflict);
      repo.reject = false;
      repo.fail = true;
      expect(await move(3), SeriesReorderResult.failed);
      expect(events.events, isEmpty);
    });

    test('reports conflict when page set mismatches server slice', () async {
      final _Repo repo = _Repo();
      final SeriesReorderResult ok =
          await ReorderSeriesPageItemsUseCase(
            repository: repo,
            events: _Events(),
          )(
            seriesId: 's1',
            page: 1,
            pageSize: 3,
            pageComicIds: <String>['a', 'x', 'c'],
            oldIndex: 0,
            newIndex: 2,
          );
      expect(ok, SeriesReorderResult.conflict);
      expect(repo.writeCalls, 0);
    });
  });
}
