import 'package:hentai_library/features/home/domain/home_alert_dismissal.dart';
import 'package:hentai_library/shared/presentation/providers/catalog_state_providers.dart';

import 'dart:async';

import 'package:hentai_library/shared/domain/library/library_age_restriction_filter.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_alert_dismiss_notifier.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_results_notifier.dart';
import 'package:hentai_library/core/util/stream_throttle.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/domain/home_page_repository.dart';
import 'package:hentai_library/features/home/public/providers/home_page_providers.dart';
import 'package:hentai_library/features/reading_stats/public.dart';
import 'package:riverpod/riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_page_dashboard_notifier.g.dart';

const Duration _kHomeScanThrottleInterval = Duration(seconds: 2);

bool _homeExcludeR18(LibraryAgeRestrictionFilter filter) {
  return filter == LibraryAgeRestrictionFilter.allAges;
}

/// 首页计数/列表使用的 Comics 年龄限制（模块当前意图）。
LibraryAgeRestrictionFilter _comicsAgeRestriction(Ref ref) {
  return ref.watch(libraryComicAgeRestrictionStateProvider);
}

/// Home page counts 单一装配缝：经 `reading_stats` public 状态。
@Riverpod(keepAlive: true)
Stream<HomePageCounts> homePageCountsStream(Ref ref) {
  final bool excludeR18 = _homeExcludeR18(_comicsAgeRestriction(ref));
  ref.watch(libraryRevisionThrottleBusyStateProvider);
  return throttleWhile(
    _observeStream(ref, homePageCountsProvider(excludeR18)),
    shouldThrottle: () => ref.read(libraryRevisionThrottleBusyStateProvider),
    interval: _kHomeScanThrottleInterval,
  );
}

/// Reading activity stats 装配缝：经 `reading_stats` 共享状态。
@Riverpod(keepAlive: true)
Stream<ReadingActivityStats> readingActivityStatsStream(Ref ref) {
  ref.watch(libraryRevisionThrottleBusyStateProvider);
  return throttleWhile(
    _observeStream(ref, readingActivityStatsProvider),
    shouldThrottle: () => ref.read(libraryRevisionThrottleBusyStateProvider),
    interval: _kHomeScanThrottleInterval,
  );
}

@Riverpod(keepAlive: true)
Stream<List<HomeLibraryAlert>> homeLibraryAlertsStream(Ref ref) {
  final HomePageRepository repository = ref.watch(homePageRepoProvider);
  ref.watch(libraryRevisionThrottleBusyStateProvider);
  ref.watch(homeProbeResultsProvider);
  final AsyncValue<Map<String, HomeAlertDismissEntry>> dismissedAsync = ref
      .watch(homeAlertDismissStoreProvider);
  final Map<String, HomeProbeResultEntry> probeResults = ref.watch(
    homeProbeResultsProvider,
  );
  return throttleWhile(
    repository.watchHomeLibraryAlerts().map((List<HomeLibraryAlert> alerts) {
      final List<HomeLibraryAlert> merged = _mergeProbeAlerts(
        alerts,
        probeResults,
      );
      final Map<String, HomeAlertDismissEntry> dismissed =
          dismissedAsync.asData?.value ??
          const <String, HomeAlertDismissEntry>{};
      return filterDismissedHomeAlerts(alerts: merged, dismissed: dismissed);
    }),
    shouldThrottle: () => ref.read(libraryRevisionThrottleBusyStateProvider),
    interval: _kHomeScanThrottleInterval,
  );
}

List<HomeLibraryAlert> _mergeProbeAlerts(
  List<HomeLibraryAlert> base,
  Map<String, HomeProbeResultEntry> probeResults,
) {
  if (probeResults.isEmpty) {
    return base;
  }
  final List<HomeLibraryAlert> merged = List<HomeLibraryAlert>.from(base);
  for (final HomeProbeResultEntry entry in probeResults.values) {
    final LibraryProbeResult result = entry.result;
    if (result.baselineMissing || result.unreachable) {
      continue;
    }
    final int pending = result.pendingCount;
    if (pending <= 0) {
      merged.removeWhere(
        (HomeLibraryAlert alert) =>
            alert.libraryId == result.libraryId &&
            alert.kind == HomeLibraryAlertKind.pendingResourcesDetected,
      );
      continue;
    }
    final int existingIndex = merged.indexWhere(
      (HomeLibraryAlert alert) => alert.libraryId == result.libraryId,
    );
    final String displayName = existingIndex >= 0
        ? merged[existingIndex].displayName
        : entry.displayName;
    final HomeLibraryAlert pendingAlert = HomeLibraryAlert(
      libraryId: result.libraryId,
      displayName: displayName,
      kind: HomeLibraryAlertKind.pendingResourcesDetected,
      pendingResourceCount: pending,
      pendingAddedCount: result.addedCount,
      pendingChangedCount: result.changedCount,
    );
    merged.removeWhere(
      (HomeLibraryAlert alert) =>
          alert.libraryId == result.libraryId &&
          alert.kind == HomeLibraryAlertKind.pendingResourcesDetected,
    );
    merged.add(pendingAlert);
  }
  return merged;
}

Stream<T> _observeStream<T>(Ref ref, StreamProvider<T> provider) {
  final controller = StreamController<T>();
  ref.listen<AsyncValue<T>>(provider, (previous, next) {
    switch (next) {
      case AsyncData<T>(:final value):
        controller.add(value);
      case AsyncError<T>(:final error, :final stackTrace):
        controller.addError(error, stackTrace);
      case AsyncLoading<T>():
        break;
    }
  }, fireImmediately: true);
  ref.onDispose(controller.close);
  return controller.stream;
}
