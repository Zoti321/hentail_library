import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/app_settings/presentation/view_models/settings_notifier.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/domain/home_page_repository.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_providers.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_visibility_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_alert_dismiss_notifier.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_results_notifier.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/libraries_notifier.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/scan_library_controller.dart';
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
    ref.listen<AsyncValue<LibrariesState>>(librariesProvider, (
      AsyncValue<LibrariesState>? _,
      AsyncValue<LibrariesState> next,
    ) {
      next.whenData((LibrariesState state) => _onLibrariesChanged(state));
    }, fireImmediately: true);
    ref.listen<bool>(homePageVisibleProvider, (_, bool visible) {
      if (visible) {
        final LibrariesState? state = ref.read(librariesProvider).asData?.value;
        if (state != null) {
          _scheduleIdleProbe(state.libraries, immediate: true);
        }
      }
    });
    ref.listen<ScanLibraryState>(scanLibraryControllerProvider, (
      ScanLibraryState? previous,
      ScanLibraryState next,
    ) {
      if (previous?.running == true && !next.running) {
        final LibrariesState? state = ref.read(librariesProvider).asData?.value;
        if (state != null) {
          _scheduleIdleProbe(state.libraries, immediate: true);
        }
      }
    });
    ref.listen<AsyncValue<AppSetting>>(settingsProvider, (
      AsyncValue<AppSetting>? _,
      AsyncValue<AppSetting> next,
    ) {
      if (next.asData?.value.libraryResourceProbeHintsEnabled != true) {
        ref.read(homeProbeResultsProvider.notifier).clear();
      }
    });
    return true;
  }

  void _onLibrariesChanged(LibrariesState state) {
    if (!_probeHintsEnabled) {
      return;
    }
    _scheduleIdleProbe(state.libraries);
  }

  bool get _probeHintsEnabled {
    return ref.read(settingsProvider).asData?.value
            .libraryResourceProbeHintsEnabled ??
        false;
  }

  void _scheduleIdleProbe(
    List<LocalLibrary> libraries, {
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

  Future<void> _probeDueLibraries(List<LocalLibrary> libraries) async {
    if (!_probeHintsEnabled || !ref.read(homePageVisibleProvider)) {
      return;
    }
    if (ref.read(scanLibraryControllerProvider).running) {
      return;
    }
    final int token = ++_runToken;
    final HomePageRepository repository = ref.read(homePageRepoProvider);
    final DateTime now = DateTime.now();
    final Duration debounce = probeDebounceForTests;
    for (final LocalLibrary library in libraries) {
      if (!isComicLibrary(library)) {
        continue;
      }
      if (token != _runToken) {
        return;
      }
      if (ref.read(scanLibraryControllerProvider).running) {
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
            .upsert(result, displayName: localLibraryDisplayName(library));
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