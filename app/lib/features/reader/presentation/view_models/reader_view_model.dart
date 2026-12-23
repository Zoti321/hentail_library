import 'package:hentai_library/features/reader/domain/reader_comic_ref.dart';
import 'package:hentai_library/features/reader/domain/auto_play_boundary_policy.dart';
import 'package:hentai_library/features/reader/application/open_reader_args.dart';
import 'package:hentai_library/features/reader/domain/spread/spread_table.dart';
import 'package:hentai_library/features/reader/domain/auto_play_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/opened_read_session.dart';
import 'package:hentai_library/features/reader/domain/read_session_capabilities.dart';
import 'package:hentai_library/features/reader/domain/read_session_source.dart';
import 'package:hentai_library/features/reader/domain/read_session_subject.dart';
import 'package:hentai_library/features/reader/presentation/shell/input/reader_tap_zone.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_auto_play_carry.dart';
import 'package:hentai_library/features/reader/presentation/reader_exit_location.dart';
import 'package:hentai_library/features/reader/presentation/routing/reader_route_context.dart';
import 'package:hentai_library/features/reader/application/manage_read_session_use_case.dart';
import 'package:hentai_library/features/app_settings/public/providers/app_settings_providers.dart';
import 'package:hentai_library/features/app_settings/public/app_settings_cross_feature_types.dart';
import 'package:hentai_library/features/reader/domain/reading_preferences.dart';
import 'package:hentai_library/features/reader/application/reading_preferences_acl.dart';
import 'package:hentai_library/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:hentai_library/features/reader/presentation/providers/session_providers.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_chrome_notifier.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_navigation_intent.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_prefetch_notifier.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_series_navigation.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_providers.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reader_view_model.freezed.dart';
part 'reader_view_model.g.dart';
part 'reader_view_model_navigation.dart';
part 'reader_view_model_auto_play.dart';

/// 翻页越界切卷的二次确认方向（末页→下一卷 / 首页→上一卷）。
enum SeriesBoundaryPrompt { none, advance, retreat }

typedef ReaderViewModelKey = ({
  String sessionKey,
  ReadSessionSource source,
  bool incognito,
  bool startFromFirstPage,
});

extension ReaderViewModelKeyX on ReaderViewModelKey {
  /// Legacy alias for [sessionKey] (Comic id or Image set opaque key).
  String get comicId => sessionKey;
}

ReaderViewModelKey readerViewModelKey(
  String comicId, {
  bool incognito = false,
  bool startFromFirstPage = false,
}) => readerViewModelKeyForSource(
  ComicReadSessionSource(comicId),
  incognito: incognito,
  startFromFirstPage: startFromFirstPage,
);

ReaderViewModelKey readerViewModelKeyForSource(
  ReadSessionSource source, {
  bool incognito = false,
  bool startFromFirstPage = false,
}) => (
  sessionKey: source.sessionKey,
  source: source,
  incognito: incognito,
  startFromFirstPage: startFromFirstPage,
);

@freezed
abstract class ReaderUiState with _$ReaderUiState {
  factory ReaderUiState({
    required ReadSessionSubject subject,
    ReaderComicRef? comic,
    required ReadSessionCapabilities capabilities,
    @Default(ReadingMode.paged) ReadingMode readingMode,
    @Default(false) bool showControls,
    @Default(1) int currentIndex,
    int? totalPagesOverride,
    @Default(SeriesBoundaryPrompt.none)
    SeriesBoundaryPrompt seriesBoundaryPrompt,
    @Default(false) bool autoScrollEnabled,
    @Default(false) bool autoPlayEnabled,
  }) = _ReaderUiState;

  ReaderUiState._();

  int get totalPages => totalPagesOverride ?? 0;

  String get sessionKey => subject.sessionKey;
}

@riverpod
class ReaderViewModel extends _$ReaderViewModel
    with _ReaderViewModelNavigation, _ReaderViewModelAutoPlay {
  @override
  Future<ReaderUiState> build(ReaderViewModelKey key) async {
    final ReadSessionSource source = key.source;
    final bool incognito = key.incognito;
    final bool startFromFirstPage = key.startFromFirstPage;
    // Do not await `.future` alone: on open failure it can hang in loading.
    // Watch AsyncValue, rethrow errors, and requireValue while still loading.
    final AsyncValue<OpenedReadSession> openAsync = ref.watch(
      readerSessionOpenFromSourceProvider(
        source: source,
        incognito: incognito,
        startFromFirstPage: startFromFirstPage,
      ),
    );
    if (openAsync.hasError) {
      Error.throwWithStackTrace(
        openAsync.error!,
        openAsync.stackTrace ?? StackTrace.current,
      );
    }
    final OpenedReadSession snapshot = openAsync.requireValue;
    final ReadingMode initialMode =
        (await _resolveInitialReadingPreferences()).readingMode;
    ref.listen(readingPreferencesProvider, (previous, next) {
      setReadingMode(next.readingMode);
    });
    final bool carryAutoPlay = ref
        .read(readerAutoPlayCarryProvider.notifier)
        .take();
    await ref
        .read(manageReadSessionUseCaseProvider)
        .beginReadSession(
          capabilities: snapshot.capabilities,
          comic: snapshot.comic,
          incognito: incognito,
          initialPageIndex: snapshot.resumePageIndex,
        );
    return ReaderUiState(
      subject: snapshot.subject,
      comic: snapshot.comic,
      capabilities: snapshot.capabilities,
      readingMode: initialMode,
      currentIndex: snapshot.resumePageIndex,
      totalPagesOverride: snapshot.totalPages > 0 ? snapshot.totalPages : null,
      autoPlayEnabled: carryAutoPlay && initialMode.supportsAutoPlay,
    );
  }

  /// 首帧偏好：已加载则直接解码；未加载时等待一次，避免阅读器先用默认档位打开。
  Future<ReadingPreferences> _resolveInitialReadingPreferences() async {
    if (ref.read(readingPreferencesRecordProvider) != null) {
      return ref.read(readingPreferencesProvider);
    }
    try {
      final AppSetting setting = await ref.read(appSettingsProvider.future);
      return ReadingPreferencesAcl.decode(readingPreferencesRecordOf(setting))
          .value;
    } catch (_) {
      return const ReadingPreferences.defaults();
    }
  }

  String get _sessionKey => (ref.$arg as ReaderViewModelKey).sessionKey;

  void toggleShowControls() {
    _updateDataState((s) => s.copyWith(showControls: !s.showControls));
  }

  void setShowControls(bool value) {
    _updateDataState((s) => s.copyWith(showControls: value));
  }

  void setReadingMode(ReadingMode value) {
    _updateDataState((ReaderUiState s) {
      if (s.readingMode == value) {
        return s;
      }
      final int remappedIndex = SpreadTable.remapPageForModeSwitch(
        fromMode: s.readingMode,
        toMode: value,
        currentPageIndex: s.currentIndex,
        totalPages: s.totalPages,
      );
      return s.copyWith(
        readingMode: value,
        currentIndex: remappedIndex,
        autoScrollEnabled: false,
        autoPlayEnabled: value.supportsAutoPlay ? s.autoPlayEnabled : false,
      );
    });
  }

  void setTotalPagesOverride(int? value) {
    _updateDataState((s) => s.copyWith(totalPagesOverride: value));
  }

  Future<ReaderReplaceReaderRouteIntent?> handleTapZone(
    ReaderTapZone zone, {
    ReaderNavContextData? navContext,
    OpenReaderArgs? session,
  }) async {
    final current = state.asData?.value;
    if (current == null) {
      return null;
    }
    if (current.showControls) {
      toggleShowControls();
      return null;
    }
    if (current.readingMode.isWebtoon) {
      toggleShowControls();
      return null;
    }
    return _handleHorizontalTap(zone, navContext: navContext, session: session);
  }

  Future<ReaderReplaceReaderRouteIntent?> _handleHorizontalTap(
    ReaderTapZone zone, {
    ReaderNavContextData? navContext,
    OpenReaderArgs? session,
  }) async {
    if (zone == ReaderTapZone.left) {
      return requestPrevPage(navContext: navContext, session: session);
    }
    if (zone == ReaderTapZone.right) {
      return requestNextPage(navContext: navContext, session: session);
    }
    toggleShowControls();
    return null;
  }

  Future<void> toggleFullscreen() async {
    await ref.read(readerChromeNotifierProvider.notifier).toggleFullscreen();
  }

  Future<void> pauseForeground() {
    return ref.read(manageReadSessionUseCaseProvider).pauseForeground();
  }

  void resumeForeground() {
    ref.read(manageReadSessionUseCaseProvider).resumeForeground();
  }

  Future<void> executeSaveProgress({
    required ReaderRouteContext routeContext,
  }) async {
    if (routeContext.incognito || !routeContext.capabilities.persistProgress) {
      return;
    }
    final ReaderUiState? currentState = state.asData?.value;
    final ManageReadSessionUseCase sessions = ref.read(
      manageReadSessionUseCaseProvider,
    );
    if (currentState != null) {
      sessions.updatePage(currentState.currentIndex);
    }
    await sessions.flushProgress();
  }

  /// 结算会话并返回退出导航意图；由 View 执行 go_router / Navigator.pop。
  Future<ReaderExitIntent> prepareExitReader({
    required ReaderRouteContext routeContext,
    required bool canPop,
  }) async {
    if (state.asData?.value.autoScrollEnabled == true) {
      setAutoScrollEnabled(false);
    }
    await ref
        .read(readerChromeNotifierProvider.notifier)
        .exitFullscreenIfNeeded();
    final ReaderUiState? currentState = state.asData?.value;
    final ReadSessionCapabilities capabilities =
        currentState?.capabilities ?? routeContext.capabilities;
    await ref
        .read(manageReadSessionUseCaseProvider)
        .exitReadSession(
          sessionKey: _sessionKey,
          capabilities: capabilities,
          incognito: routeContext.incognito,
          currentPageIndex: currentState?.currentIndex,
        );
    ref.read(readerPrefetchNotifierProvider.notifier).clearComic(_sessionKey);
    if (capabilities.exitPolicy == ReadSessionExitPolicy.popRoute) {
      return const ReaderExitPopIntent();
    }
    final String? goLocation = resolveReaderExitNavigation(
      canPop: canPop,
      comicId: routeContext.sessionKey,
    );
    if (goLocation == null) {
      return const ReaderExitPopIntent();
    }
    return ReaderExitGoIntent(goLocation);
  }
}
