import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:riverpod/misc.dart' show Override;

class _CountsRepo implements ComicTrashRepository {
  _CountsRepo(this.counts);

  final TrashedComicCounts counts;
  int countCalls = 0;

  @override
  Future<TrashedComicCounts> countTrashed() async {
    countCalls += 1;
    return counts;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'comicTrashMediaSummaryProvider returns Comic trash counts only',
    () async {
      final _CountsRepo repo = _CountsRepo((
        total: 4,
        local: 3,
        remote: 1,
      ));
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          ...domainEventBusOverrides(),
          comicTrashRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final TrashedComicCounts summary = await container.read(
        comicTrashMediaSummaryProvider.future,
      );

      expect(summary, (total: 4, local: 3, remote: 1));
      expect(repo.countCalls, 1);
    },
  );
}
