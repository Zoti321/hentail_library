import 'package:hentai_library/features/series/application/reorder_series_page_items_use_case.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:test/test.dart';

class _Repo implements SeriesRepository {
  List<String> ordered = <String>['a', 'b', 'c', 'd', 'e', 'f'];
  List<String>? lastWritten;
  int writeCalls = 0;

  @override
  Future<List<String>> listOrderedComicIds(String seriesId) async =>
      List<String>.of(ordered);

  @override
  Future<void> setSeriesItemsOrder({
    required String seriesId,
    required List<String> orderedComicIds,
  }) async {
    writeCalls += 1;
    lastWritten = List<String>.of(orderedComicIds);
    ordered = List<String>.of(orderedComicIds);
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
      final bool ok =
          await ReorderSeriesPageItemsUseCase(repository: repo, events: events)(
            seriesId: 's1',
            page: 2,
            pageSize: 3,
            pageComicIds: <String>['d', 'e', 'f'],
            oldIndex: 0,
            newIndex: 3,
          );

      expect(ok, isTrue);
      expect(repo.writeCalls, 1);
      expect(repo.lastWritten, <String>['a', 'b', 'c', 'e', 'f', 'd']);
      expect(events.events, hasLength(1));
      expect(events.events.single, isA<LibraryCatalogChanged>());
    });

    test('returns false when page set mismatches server slice', () async {
      final _Repo repo = _Repo();
      final bool ok =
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
      expect(ok, isFalse);
      expect(repo.writeCalls, 0);
    });
  });
}
