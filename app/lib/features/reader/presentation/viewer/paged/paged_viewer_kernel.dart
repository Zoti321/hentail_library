import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/viewer/reader_viewer_controller.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_viewport_constants.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/resume_visible_sync_gate.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 页（1-based）→ PageView item 索引。
typedef ReaderViewportItemIndexForPage = int Function(int pageOneBased);

/// PageView item 索引 → 该 item 的首个页（1-based）。
typedef ReaderViewportPageForItemIndex = int Function(int itemIndex);

typedef ReaderViewportItemBuilder = Widget Function(
  BuildContext context,
  int itemIndex,
  String sessionKey,
  List<ReaderPageImageData> imageList,
  double slotLogicalWidth,
);

/// 单页 / 双页视口共用的翻页 kernel。
///
/// 只承载与「索引 ↔ 页」语义无关的部分：PageController、resume gate、偏好页
/// 对齐、滚轮翻页、prefetch 槽位与可见页回写。拼页差异由
/// [itemIndexForPage] / [pageForItemIndex] / [itemBuilder] 注入。
class PagedViewerKernel extends HookConsumerWidget {
  const PagedViewerKernel({
    super.key,
    required this.viewKey,
    required this.comicId,
    required this.totalPages,
    required this.imageList,
    required this.initialPage,
    required this.initialItemIndex,
    required this.itemCount,
    required this.itemIndexForPage,
    required this.pageForItemIndex,
    required this.slotLogicalWidth,
    required this.itemBuilder,
    this.prefetchBinder = const SizedBox.shrink(),
    this.reverse = false,
    this.fallback,
    this.viewerController,
    this.onRequestNextPage,
    this.onRequestPrevPage,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
  final int totalPages;
  final List<ReaderPageImageData> imageList;

  /// Viewer seed page（0-based）— must mirror session [currentIndex] on remount.
  final int initialPage;
  final int initialItemIndex;
  final int itemCount;
  final ReaderViewportItemIndexForPage itemIndexForPage;
  final ReaderViewportPageForItemIndex pageForItemIndex;
  final double slotLogicalWidth;
  final ReaderViewportItemBuilder itemBuilder;
  final Widget prefetchBinder;

  /// RTL 翻页：`PageView` 视觉顺序反转（页码语义仍为 1→N）。
  final bool reverse;

  /// 非 null 时代替 [PageView] 渲染（页数据未就绪 / 出错）。
  final Widget? fallback;
  final ReaderViewerController? viewerController;
  final Future<void> Function()? onRequestNextPage;
  final Future<void> Function()? onRequestPrevPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PageController pageController = usePageController(
      initialPage: initialItemIndex,
    );
    final ObjectRef<bool> isProgrammaticScroll = useRef<bool>(false);
    final ObjectRef<int> alignGeneration = useRef<int>(0);
    final ObjectRef<ResumeVisibleSyncGate> resumeSyncGate =
        useRef<ResumeVisibleSyncGate>(ResumeVisibleSyncGate());
    final ObjectRef<DateTime?> lastWheelAt = useRef<DateTime?>(null);
    const int wheelThrottleMs = 200;

    int readCurrentIndex() =>
        ref
            .read(readerViewModelProvider(viewKey))
            .asData
            ?.value
            .currentIndex ??
        (initialPage + 1);

    // Session currentIndex is the only page truth — never re-apply session
    // preferred over a navigated/remapped index after mode remount.
    useEffect(() {
      resumeSyncGate.value = ResumeVisibleSyncGate();
      resumeSyncGate.value.beginProgrammaticAlign(
        targetOneBased: readCurrentIndex(),
      );
      return null;
    }, <Object?>[comicId]);
    useEffect(() {
      if (imageList.isEmpty) {
        return null;
      }
      // itemCount 0→N can reset PageView; hold sync until resume target shows.
      resumeSyncGate.value.beginProgrammaticAlign(
        targetOneBased: readCurrentIndex(),
      );
      return null;
    }, <Object?>[imageList.length]);

    void alignToIndex(int currentIndex) {
      if (!pageController.hasClients || imageList.isEmpty) {
        return;
      }
      final int targetItem = itemIndexForPage(currentIndex);
      final int currentItem =
          pageController.page?.round() ?? pageController.initialPage;
      if (currentItem == targetItem) {
        resumeSyncGate.value.onVisibleIndex(currentIndex);
        return;
      }
      isProgrammaticScroll.value = true;
      resumeSyncGate.value.beginProgrammaticAlign(targetOneBased: currentIndex);
      final int generation = ++alignGeneration.value;
      if ((currentItem - targetItem).abs() > 1) {
        pageController.jumpToPage(targetItem);
        resumeSyncGate.value.onVisibleIndex(currentIndex);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted || generation != alignGeneration.value) {
            return;
          }
          isProgrammaticScroll.value = false;
        });
        return;
      }
      unawaited(
        pageController
            .animateToPage(
              targetItem,
              duration: kReaderPageTurnAnimationDuration,
              curve: Curves.easeInOut,
            )
            .whenComplete(() {
              if (!context.mounted || generation != alignGeneration.value) {
                return;
              }
              resumeSyncGate.value.onVisibleIndex(currentIndex);
              isProgrammaticScroll.value = false;
            }),
      );
    }

    final ObjectRef<void Function(int)> alignRef =
        useRef<void Function(int)>(alignToIndex);
    alignRef.value = alignToIndex;
    useEffect(() {
      final ReaderViewerController? c = viewerController;
      if (c == null) {
        return null;
      }
      c.attach((int pageOneBased) => alignRef.value(pageOneBased));
      return c.detach;
    }, <Object?>[viewerController]);

    ref.listen<int>(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) =>
            value.asData?.value.currentIndex ?? 1,
      ),
      (int? previous, int next) {
        final int targetItem = itemIndexForPage(next);
        final int? currentItem = pageController.hasClients
            ? (pageController.page?.round() ?? pageController.initialPage)
            : null;
        if (currentItem == targetItem) {
          resumeSyncGate.value.onVisibleIndex(next);
          return;
        }
        alignToIndex(next);
      },
    );

    final Widget? rejected = fallback;
    if (rejected != null) {
      return rejected;
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width,
            ),
            child: Listener(
              onPointerSignal: (PointerSignalEvent event) =>
                  _handlePointerSignal(
                    event,
                    ref: ref,
                    viewKey: viewKey,
                    lastWheelAt: lastWheelAt,
                    wheelThrottleMs: wheelThrottleMs,
                    onRequestNextPage: onRequestNextPage,
                    onRequestPrevPage: onRequestPrevPage,
                  ),
              child: PageView.builder(
                controller: pageController,
                reverse: reverse,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (int itemIndex) => _handlePageChanged(
                  itemIndex,
                  ref: ref,
                  viewKey: viewKey,
                  isProgrammaticScroll: isProgrammaticScroll,
                  resumeSyncGate: resumeSyncGate,
                ),
                itemCount: itemCount,
                itemBuilder: (BuildContext context, int itemIndex) =>
                    itemBuilder(
                      context,
                      itemIndex,
                      comicId,
                      imageList,
                      slotLogicalWidth,
                    ),
              ),
            ),
          ),
        ),
        prefetchBinder,
      ],
    );
  }

  void _handlePointerSignal(
    PointerSignalEvent event, {
    required WidgetRef ref,
    required ReaderViewModelKey viewKey,
    required ObjectRef<DateTime?> lastWheelAt,
    required int wheelThrottleMs,
    required Future<void> Function()? onRequestNextPage,
    required Future<void> Function()? onRequestPrevPage,
  }) {
    if (event is! PointerScrollEvent) {
      return;
    }
    final double dy = event.scrollDelta.dy;
    if (dy == 0) {
      return;
    }
    final DateTime now = DateTime.now();
    final DateTime? last = lastWheelAt.value;
    if (last != null && now.difference(last).inMilliseconds < wheelThrottleMs) {
      return;
    }
    lastWheelAt.value = now;
    final ReaderViewModel notifier = ref.read(
      readerViewModelProvider(viewKey).notifier,
    );
    if (dy > 0) {
      if (onRequestNextPage != null) {
        unawaited(onRequestNextPage());
      } else {
        notifier.nextPage();
      }
      return;
    }
    if (onRequestPrevPage != null) {
      unawaited(onRequestPrevPage());
    } else {
      notifier.prevPage();
    }
  }

  void _handlePageChanged(
    int itemIndex, {
    required WidgetRef ref,
    required ReaderViewModelKey viewKey,
    required ObjectRef<bool> isProgrammaticScroll,
    required ObjectRef<ResumeVisibleSyncGate> resumeSyncGate,
  }) {
    if (isProgrammaticScroll.value) {
      return;
    }
    final int? applyIndex = resumeSyncGate.value.onVisibleIndex(
      pageForItemIndex(itemIndex),
    );
    if (applyIndex == null) {
      return;
    }
    ref.read(readerViewModelProvider(viewKey).notifier).setIndex(applyIndex);
  }
}
