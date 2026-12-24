import 'package:eromi/shared/presentation/providers/catalog_state_providers.dart';
import 'package:eromi/core/util/stream_throttle.dart';
import 'package:eromi/features/home/domain/home_page_repository.dart';
import 'package:eromi/features/home/public/providers/home_page_providers.dart';
import 'package:eromi/features/home/domain/home_library_stat.dart';
import 'package:eromi/shared/domain/library/library_age_restriction_filter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_library_stats_stream.g.dart';

const Duration _kHomeLibraryStatsThrottleInterval = Duration(seconds: 2);

bool _excludeR18(LibraryAgeRestrictionFilter filter) {
  return filter == LibraryAgeRestrictionFilter.allAges;
}

/// 各库漫画/系列计数（Home 仪表盘与库管理面板共用）。
@Riverpod(keepAlive: true)
Stream<List<HomeLibraryStat>> homeLibraryStatsStream(Ref ref) {
  final HomePageRepository repository = ref.watch(homePageRepoProvider);
  final bool excludeR18 = _excludeR18(
    ref.watch(libraryComicAgeRestrictionStateProvider),
  );
  ref.watch(libraryRevisionThrottleBusyStateProvider);
  return throttleWhile(
    repository.watchLibraryStats(excludeR18: excludeR18),
    shouldThrottle: () => ref.read(libraryRevisionThrottleBusyStateProvider),
    interval: _kHomeLibraryStatsThrottleInterval,
  );
}
