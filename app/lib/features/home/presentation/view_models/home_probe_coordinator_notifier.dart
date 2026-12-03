import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:hentai_library/features/home/domain/home_probe_library.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/domain/home_page_repository.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_providers.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_visibility_provider.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_providers.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_alert_dismiss_notifier.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_preferences_notifier.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_results_notifier.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_probe_coordinator_notifier.g.dart';

const Duration _kProbeDebounce = Duration(minutes: 15);

@Riverpod(keepAlive: true)
class HomeProbeCoordinator extends _$HomeProbeCoordinator {
  final Map<String, DateTime> _lastProbedAt = <String, DateTime>{};
  Timer? _idleTimer;
  int _runToken = 0;

  @visibleForTesting
  static Duration? idleDelayForTests;

  @visibleForTesting
  static Duration probeDebounceForTests = _kProbeDebounce;

  @override
  bool build() {
    ref.onDispose(() {
      _runToken++;
      _idleTimer?.cancel();
    });
    ref.listen<List<HomeProbeLibrary>>(homeProbeLibrariesProvider, (
      List<HomeProbeLibrary>? _,
      List<HomeProbeLibrary> next,
    ) {
      _onLibrariesChanged(next);
    }, fireImmediately: true);
    ref.listen<bool>(homePageVisibleProvider, (_, bool visible) {
      if (visible) {
        _scheduleIdleProbe(
          ref.read(homeProbeLibrariesProvider),
          immediate: true,
        );
      }
    });
    ref.listen<bool>(homeProbeScanRunningProvider, (
      bool? previous,
      bool running,
    ) {
      if (previous == true && !running) {
        _scheduleIdleProbe(
          ref.read(homeProbeLibrariesProvider),
          immediate: true,
        );
      }
    });
    ref.listen<AsyncValue<HomeProbePreferences>>(homeProbePreferencesProvider, (
      AsyncValue<HomeProbePreferences>? _,
      AsyncValue<HomeProbePreferences> next,
    ) {
      if (next.asData?.value.hintsEnabled != true) {
        ref.read(homeProbeResultsProvider.notifier).clear();
      }
    });
    return true;
  }

  void _onLibrariesChanged(List<HomeProbeLibrary> libraries) {
    if (!_probeHintsEnabled) {
      return;
    }
    _scheduleIdleProbe(libraries);
  }

  bool get _probeHintsEnabled {
    return ref.read(homeProbePreferencesProvider).asData?.value.hintsEnabled ??
        HomeProbePreferences.defaultHintsEnabled;
  }

  void _scheduleIdleProbe(
    List<HomeProbeLibrary> libraries, {
    bool immediate = false,
  }) {
    if (!_probeHintsEnabled || !ref.read(homePageVisibleProvider)) {
      return;
    }
    _idleTimer?.cancel();
    final Duration delay = immediate
        ? Duration.zero
        : (idleDelayForTests ?? const Duration(seconds: 2));
    _idleTimer = Timer(delay, () {
      SchedulerBinding.instance.scheduleTask<void>(
        () => unawaited(_probeDueLibraries(libraries)),
        Priority.idle,
      );
    });
  }

  Future<void> _probeDueLibraries(List<HomeProbeLibrary> libraries) async {
    if (!_probeHintsEnabled || !ref.read(homePageVisibleProvider)) {
      return;
    }
    if (ref.read(homeProbeScanRunningProvider)) {
      return;
    }
    final int token = ++_runToken;
    final HomePageRepository repository = ref.read(homePageRepoProvider);
    final DateTime now = DateTime.now();
    final Duration debounce = probeDebounceForTests;
    for (final HomeProbeLibrary library in libraries) {
      if (!library.comicCatalog) {
        continue;
      }
      if (token != _runToken) {
        return;
      }
      if (ref.read(homeProbeScanRunningProvider)) {
        return;
      }
      final DateTime? last = _lastProbedAt[library.libraryId];
      if (last != null && now.difference(last) < debounce) {
        continue;
      }
      try {
        final LibraryProbeResult result = await repository.probeLibrary(
          libraryId: library.libraryId,
        );
        if (token != _runToken) {
          return;
        }
        _lastProbedAt[library.libraryId] = now;
        ref
            .read(homeProbeResultsProvider.notifier)
            .upsert(result, displayName: library.displayName);
        await ref
            .read(homeAlertDismissStoreProvider.notifier)
            .clearForLibraryKind(
              library.libraryId,
              HomeLibraryAlertKind.pendingResourcesDetected,
            );
      } catch (_) {
        // Probe failures are non-fatal; next idle cycle retries after debounce.
      }
    }
  }
}
