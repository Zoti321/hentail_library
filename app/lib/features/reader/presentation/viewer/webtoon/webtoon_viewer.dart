import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_viewport_constants.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_viewport_pages.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_zoom_layout.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/resume_visible_sync_gate.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_page_aspect_ratios.dart';
import 'package:hentai_library/features/reader/presentation/session/reader_session_bindings.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/viewer/reader_viewer_controller.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_page_tile.dart';
import 'package:hentai_library/features/reader/domain/reading_preferences.dart';
import 'package:hentai_library/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class WebtoonViewer extends HookConsumerWidget {
  const WebtoonViewer({
    super.key,
    required this.viewKey,
    required this.comicId,
    this.viewerController,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
  final ReaderViewerController? viewerController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReaderViewModelKey viewKey = this.viewKey;
    // Do not watch currentIndex here — scroll setIndex must not rebuild the list.
    final int seedIndex =
        ref.read(readerViewModelProvider(viewKey)).asData?.value.currentIndex ??
        1;
    final String? sessionKey = ref.watch(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) => value.asData?.value.sessionKey,
      ),
    );
    if (sessionKey == null) {
      return const SizedBox.expand();
    }

    final ReaderViewportPages resolvedPages = resolveReaderViewportPages(
      ref.watch(comicImagesProvider(comicId: comicId)),
    );
    final List<ReaderPageImageData> imageList = switch (resolvedPages) {
      ReaderViewportPagesReady(:final List<ReaderPageImageData> pages) => pages,
      ReaderViewportPagesLoading() ||
      ReaderViewportPagesError() ||
      ReaderViewportPagesEmpty() => const <ReaderPageImageData>[],
    };

    final ReaderViewModel controller = ref.read(
      readerViewModelProvider(viewKey).notifier,
    );
    final ItemScrollController itemScrollController = useMemoized(
      ItemScrollController.new,
    );
    final ItemPositionsListener itemPositionsListener = useMemoized(
      ItemPositionsListener.create,
    );

    final ObjectRef<int?> lastVisibleMainIndex = useRef<int?>(null);
    final ObjectRef<bool> isProgrammaticScroll = useRef<bool>(false);

    /// Blocks visible→index sync until resume target is actually on screen.
    final ObjectRef<ResumeVisibleSyncGate> resumeSyncGate =
        useRef<ResumeVisibleSyncGate>(ResumeVisibleSyncGate());
    final ObjectRef<int> scrollGeneration = useRef<int>(0);
    final ObjectRef<int?> frozenInitialScrollIndex = useRef<int?>(null);
    if (imageList.isNotEmpty && frozenInitialScrollIndex.value == null) {
      final int initialOneBased = seedIndex.clamp(1, imageList.length);
      frozenInitialScrollIndex.value = initialOneBased - 1;
      resumeSyncGate.value.beginProgrammaticAlign(
        targetOneBased: initialOneBased,
      );
    }
    final int initialScrollIndex = frozenInitialScrollIndex.value ?? 0;
    final Size viewportSize = MediaQuery.sizeOf(context);
    final ReadingPreferences displayPrefs = ref.watch(
      readingPreferencesProvider,
    );
    final ReaderZoomMode zoomMode = displayPrefs.zoomMode;
    final int sideMarginPercent = displayPrefs.webtoonSideMarginPercent;
    final bool pageGapEnabled = displayPrefs.webtoonPageGapEnabled;
    final double slotLogicalWidth = readerContinuousSlotLogicalWidth(
      viewportSize.width,
      marginPercent: sideMarginPercent,
    );

    void executeScrollToIndex(int targetIndexOneBased) {
      if (!context.mounted || !itemScrollController.isAttached) {
        return;
      }
      isProgrammaticScroll.value = true;
      resumeSyncGate.value.beginProgrammaticAlign(
        targetOneBased: targetIndexOneBased,
      );
      itemScrollController.jumpTo(index: targetIndexOneBased - 1, alignment: 0);
      lastVisibleMainIndex.value = targetIndexOneBased;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) {
          return;
        }
        isProgrammaticScroll.value = false;
      });
    }

    void scheduleScrollToIndex(int targetIndexOneBased, int generation) {
      void attempt() {
        if (!context.mounted || generation != scrollGeneration.value) {
          return;
        }
        if (!itemScrollController.isAttached) {
          WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
          return;
        }
        executeScrollToIndex(targetIndexOneBased);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
    }

    final ObjectRef<void Function(int)> moveRef = useRef<void Function(int)>((
      int page,
    ) {
      final int generation = ++scrollGeneration.value;
      scheduleScrollToIndex(page, generation);
    });
    moveRef.value = (int page) {
      final int generation = ++scrollGeneration.value;
      scheduleScrollToIndex(page, generation);
    };
    useEffect(() {
      final ReaderViewerController? c = viewerController;
      if (c == null) {
        return null;
      }
      c.attach((int pageOneBased) => moveRef.value(pageOneBased));
      return c.detach;
    }, <Object?>[viewerController]);

    useEffect(() {
      void handleVisiblePositionChange() {
        if (isProgrammaticScroll.value || imageList.isEmpty) {
          return;
        }
        final int? visibleIndex = _resolvePrimaryVisibleIndex(
          itemPositionsListener.itemPositions.value,
        );
        if (visibleIndex == null) {
          return;
        }
        final int visibleIndexOneBased = visibleIndex + 1;
        final int? applyIndex = resumeSyncGate.value.onVisibleIndex(
          visibleIndexOneBased,
        );
        if (applyIndex == null) {
          return;
        }
        if (lastVisibleMainIndex.value == applyIndex) {
          return;
        }
        lastVisibleMainIndex.value = applyIndex;
        final int current =
            ref
                .read(readerViewModelProvider(viewKey))
                .asData
                ?.value
                .currentIndex ??
            1;
        if (current == applyIndex) {
          return;
        }
        controller.setIndex(applyIndex);
      }

      itemPositionsListener.itemPositions.addListener(
        handleVisiblePositionChange,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) {
          return;
        }
        handleVisiblePositionChange();
      });
      return () {
        itemPositionsListener.itemPositions.removeListener(
          handleVisiblePositionChange,
        );
      };
    }, <Object?>[itemPositionsListener, imageList.length, controller]);

    useEffect(() {
      if (imageList.isEmpty) {
        lastVisibleMainIndex.value = null;
        isProgrammaticScroll.value = false;
        resumeSyncGate.value = ResumeVisibleSyncGate();
      }
      return null;
    }, <Object?>[imageList.length]);

    // External jumps (slider / resume / setIndex from chrome) — not scroll sync.
    ref.listen<int>(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) =>
            value.asData?.value.currentIndex ?? 1,
      ),
      (int? previous, int next) {
        if (imageList.isEmpty) {
          return;
        }
        final int safeIndex = next.clamp(1, imageList.length);
        if (safeIndex == lastVisibleMainIndex.value) {
          return;
        }
        final bool shouldSkipInitialTopScroll =
            safeIndex == 1 && lastVisibleMainIndex.value == null;
        if (shouldSkipInitialTopScroll) {
          lastVisibleMainIndex.value = 1;
          resumeSyncGate.value.beginProgrammaticAlign(targetOneBased: 1);
          return;
        }
        lastVisibleMainIndex.value = safeIndex;
        final int generation = ++scrollGeneration.value;
        scheduleScrollToIndex(safeIndex, generation);
      },
    );

    final playback = readerViewModelProvider(viewKey)
        .select((value) => value.asData?.value.autoScrollEnabled ?? false);
    final bool playing = ref.watch(playback);
    // A queued frame can run before the rebuild, especially on app resume.
    final activeTicker = useRef<Ticker?>(null);
    ref.listen(playback, (_, bool next) {
      if (!next) activeTicker.value?.stop();
    });
    final scrollable = useRef<ScrollableState?>(null);
    final pointerDown = useRef<bool>(false);
    final bool canScroll =
        !reduceMotionOf(context) &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        imageList.isNotEmpty;
    final int seconds = displayPrefs.autoScrollSecondsPerScreen;
    void pause() {
      if (playing) controller.setAutoScrollEnabled(false);
    }

    useEffect(() {
      if (!playing) return null;
      if (!canScroll) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) pause();
        });
        return null;
      }
      Duration previous = Duration.zero;
      void tickAutoScroll(Duration elapsed) {
        final Duration delta = elapsed - previous;
        previous = elapsed;
        final ScrollableState? list = scrollable.value;
        if (list == null ||
            !list.mounted ||
            pointerDown.value ||
            isProgrammaticScroll.value) {
          return;
        }
        final ScrollPosition position = list.position;
        if (!position.hasContentDimensions || !position.hasViewportDimension) {
          return;
        }
        // Re-read the live extent: images can change height after decoding.
        if (position.extentAfter <= 0) {
          pause();
          return;
        }
        final double distance =
            position.viewportDimension *
            delta.inMicroseconds /
            (seconds * Duration.microsecondsPerSecond);
        if (distance > 0) {
          position.jumpTo(
            position.pixels + math.min(distance, position.extentAfter),
          );
        }
      }

      final Ticker ticker = Ticker(tickAutoScroll)..start();
      activeTicker.value = ticker;
      void handleLifecycle(AppLifecycleState state) {
        if (state != AppLifecycleState.resumed) pause();
      }

      final AppLifecycleListener lifecycle = AppLifecycleListener(
        onStateChange: handleLifecycle,
      );
      return () {
        lifecycle.dispose();
        activeTicker.value = null;
        ticker.dispose();
      };
    }, <Object?>[playing, canScroll, seconds, controller]);

    final Widget pageList = ScrollablePositionedList.builder(
      itemScrollController: itemScrollController,
      itemPositionsListener: itemPositionsListener,
      initialScrollIndex: initialScrollIndex,
      physics: const ClampingScrollPhysics(),
      itemCount: imageList.length,
      itemBuilder: (BuildContext context, int index) {
        final ReaderPageImageData imageData = imageList[index];
        final String aspectKey = readerPageAspectRatioKey(
          sessionKey,
          imageData.archivePageIndex,
        );
        final double resolvedAspect = ref.watch(
          readerPageAspectRatiosProvider.select(
            (Map<String, double> ratios) =>
                ratios[aspectKey] ?? kReaderDefaultPageAspectRatio,
          ),
        );
        final Widget image = ReaderPageTile(
          sessionKey: sessionKey,
          imageData: imageData,
          slotLogicalWidth: slotLogicalWidth,
          enableCrossfade: false,
          fit: readerZoomBoxFit(zoomMode),
        );
        final Widget item = ReaderZoomContinuousItem(
          mode: zoomMode,
          viewportWidth: slotLogicalWidth,
          viewportHeight: viewportSize.height,
          aspectRatio: resolvedAspect,
          child: image,
        );
        if (!pageGapEnabled || index >= imageList.length - 1) {
          return item;
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: kReaderWebtoonPageGap),
          child: item,
        );
      },
    );
    void handlePointerSignal(PointerSignalEvent event) {
      if (event is PointerScrollEvent) pause();
    }

    bool handleScrollStart(ScrollStartNotification notification) {
      if (notification.dragDetails != null) pause();
      return false;
    }

    bool handleMetrics(ScrollMetricsNotification event) {
      // The positioned list owns its controller. Track the outer
      // vertical scrollable, ignoring horizontal pans inside pages.
      if (event.depth == 0 && event.metrics.axis == Axis.vertical) {
        scrollable.value = Scrollable.maybeOf(
          event.context,
          axis: Axis.vertical,
        );
      }
      return false;
    }

    final Widget viewport = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: slotLogicalWidth),
        child: Listener(
          onPointerDown: (_) => pointerDown.value = true,
          onPointerUp: (_) => pointerDown.value = false,
          onPointerCancel: (_) => pointerDown.value = false,
          onPointerSignal: handlePointerSignal,
          onPointerPanZoomStart: (_) => pause(),
          child: NotificationListener<ScrollStartNotification>(
            onNotification: handleScrollStart,
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: handleMetrics,
              child: pageList,
            ),
          ),
        ),
      ),
    );
    if (resolvedPages is! ReaderViewportPagesReady) {
      return ReaderViewportPagesFeedback(pages: resolvedPages);
    }
    return ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: viewport,
    );
  }
}

int? _resolvePrimaryVisibleIndex(Iterable<ItemPosition> positions) {
  final List<ItemPosition> visiblePositions = positions.where((
    ItemPosition position,
  ) {
    return position.itemTrailingEdge > 0 && position.itemLeadingEdge < 1;
  }).toList();
  if (visiblePositions.isEmpty) {
    return null;
  }
  final List<ItemPosition> nonNegativeLeadingCandidates = visiblePositions
      .where((ItemPosition position) => position.itemLeadingEdge >= -0.001)
      .toList();
  final List<ItemPosition> candidates = nonNegativeLeadingCandidates.isNotEmpty
      ? nonNegativeLeadingCandidates
      : visiblePositions;
  candidates.sort((ItemPosition left, ItemPosition right) {
    final double leftDistanceToTop = left.itemLeadingEdge.abs();
    final double rightDistanceToTop = right.itemLeadingEdge.abs();
    final int leadingEdgeCompare = leftDistanceToTop.compareTo(
      rightDistanceToTop,
    );
    if (leadingEdgeCompare != 0) {
      return leadingEdgeCompare;
    }
    final int visibleRatioCompare = _calculateVisibleRatio(right)
        .compareTo(_calculateVisibleRatio(left));
    if (visibleRatioCompare != 0) {
      return visibleRatioCompare;
    }
    return left.index.compareTo(right.index);
  });
  return candidates.first.index;
}

double _calculateVisibleRatio(ItemPosition position) {
  final double visibleTopEdge = math.max(position.itemLeadingEdge, 0);
  final double visibleBottomEdge = math.min(position.itemTrailingEdge, 1);
  return (visibleBottomEdge - visibleTopEdge).clamp(0.0, 1.0);
}
