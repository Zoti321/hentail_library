import 'package:flutter/material.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_preferences.dart';
import 'package:hentai_library/features/reader/domain/spread_navigation.dart';
import 'package:hentai_library/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:hentai_library/features/reader/presentation/session/reader_session_bindings.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/widgets/reader_image_item.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_page_crossfade_policy.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_prefetch_hook.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_constants.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_kernel.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_pages.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_zoom_layout.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class DualPageViewport extends HookConsumerWidget {
  const DualPageViewport({
    super.key,
    required this.viewKey,
    required this.comicId,
    required this.readingMode,
    required this.initialPage,
    required this.preferredPageIndex,
    this.onRequestNextPage,
    this.onRequestPrevPage,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
  final ReadingMode readingMode;
  final int initialPage;
  final int? preferredPageIndex;
  final Future<void> Function()? onRequestNextPage;
  final Future<void> Function()? onRequestPrevPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReaderViewModelKey viewKey = this.viewKey;
    final int totalPages = ref.watch(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) =>
            value.asData?.value.totalPages ?? 1,
      ),
    );
    final ReadingMode activeMode = ref.watch(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) =>
            value.asData?.value.readingMode ?? readingMode,
      ),
    );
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
    final ReadingPreferences prefs = ref.watch(readingPreferencesProvider);
    final ReaderZoomMode zoomMode = prefs.zoomMode;
    final bool rtl =
        prefs.pageReadingDirection == PageReadingDirection.rightToLeft;
    final int safeTotalPages = totalPages > 0 ? totalPages : 1;
    final int spreadCount = SpreadNavigation.totalSpreads(
      mode: activeMode,
      totalPages: safeTotalPages,
    );
    final int initialSpread = SpreadNavigation.spreadIndexForPage(
      mode: activeMode,
      totalPages: safeTotalPages,
      pageIndex: initialPage + 1,
    );
    final double slotLogicalWidth = readerDualPageSlotLogicalWidth(
      MediaQuery.sizeOf(context).width,
    );

    return ReaderPagedViewportKernel(
      viewKey: viewKey,
      comicId: comicId,
      totalPages: totalPages,
      imageList: imageList,
      initialPage: initialPage,
      initialItemIndex: initialSpread,
      preferredPageIndex: preferredPageIndex,
      itemCount: spreadCount,
      itemIndexForPage: (int pageOneBased) =>
          SpreadNavigation.spreadIndexForPage(
            mode: activeMode,
            totalPages: safeTotalPages,
            pageIndex: pageOneBased,
          ),
      pageForItemIndex: (int itemIndex) =>
          SpreadNavigation.primaryPageForSpread(
            mode: activeMode,
            totalPages: safeTotalPages,
            spreadIndex: itemIndex,
          ),
      slotLogicalWidth: slotLogicalWidth,
      reverse: rtl,
      itemBuilder:
          (
            BuildContext context,
            int spreadIndex,
            String sessionKey,
            List<ReaderPageImageData> imageList,
            double slotLogicalWidth,
          ) => _DualSpreadPage(
            sessionKey: sessionKey,
            pages: SpreadNavigation.pagesInSpread(
              mode: activeMode,
              totalPages: safeTotalPages,
              spreadIndex: spreadIndex,
            ),
            imageList: imageList,
            slotLogicalWidth: slotLogicalWidth,
            zoomMode: zoomMode,
            rtl: rtl,
          ),
      prefetchBinder: _DualPagePrefetchBinder(
        viewKey: viewKey,
        comicId: comicId,
        totalPages: safeTotalPages,
        slotLogicalWidth: slotLogicalWidth,
        imageList: imageList,
        readingMode: activeMode,
      ),
      fallback: resolvedPages is ReaderViewportPagesReady
          ? null
          : ReaderViewportPagesFeedback(pages: resolvedPages),
      onRequestNextPage: onRequestNextPage,
      onRequestPrevPage: onRequestPrevPage,
    );
  }
}

class _DualPagePrefetchBinder extends HookConsumerWidget {
  const _DualPagePrefetchBinder({
    required this.viewKey,
    required this.comicId,
    required this.totalPages,
    required this.slotLogicalWidth,
    required this.imageList,
    required this.readingMode,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
  final int totalPages;
  final double slotLogicalWidth;
  final List<ReaderPageImageData> imageList;
  final ReadingMode readingMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int currentIndex =
        ref.watch(
          readerViewModelProvider(viewKey).select(
            (AsyncValue<ReaderUiState> value) =>
                value.asData?.value.currentIndex ?? 1,
          ),
        );
    final int currentSpread = SpreadNavigation.spreadIndexForPage(
      mode: readingMode,
      totalPages: totalPages,
      pageIndex: currentIndex,
    );
    // 当前 spread + 左右邻 spread：覆盖 PageView 默认缓存邻页，避免
    // prefetch evict 删盘后 keepAlive 仍握着失效 FilePath。
    final List<int> prefetchExtras = <int>[
      ...SpreadNavigation.pagesInSpread(
        mode: readingMode,
        totalPages: totalPages,
        spreadIndex: currentSpread,
      ),
      if (currentSpread > 0)
        ...SpreadNavigation.pagesInSpread(
          mode: readingMode,
          totalPages: totalPages,
          spreadIndex: currentSpread - 1,
        ),
      ...SpreadNavigation.pagesInSpread(
        mode: readingMode,
        totalPages: totalPages,
        spreadIndex: currentSpread + 1,
      ),
    ];
    useReaderPrefetchWindow(
      ref: ref,
      context: context,
      comicId: comicId,
      centerPageOneBased: currentIndex,
      totalPages: totalPages,
      slotLogicalWidth: slotLogicalWidth,
      imageList: imageList,
      extraPageIndexesOneBased: prefetchExtras,
    );
    return const SizedBox.shrink();
  }
}

class _DualSpreadPage extends StatelessWidget {
  const _DualSpreadPage({
    required this.sessionKey,
    required this.pages,
    required this.imageList,
    required this.slotLogicalWidth,
    required this.zoomMode,
    required this.rtl,
  });

  final String sessionKey;
  final List<int> pages;
  final List<ReaderPageImageData> imageList;
  final double slotLogicalWidth;
  final ReaderZoomMode zoomMode;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    final bool enableCrossfade = readerPageCrossfadeEnabled(
      reduceMotion: MediaQuery.disableAnimationsOf(context),
    );
    if (pages.isEmpty) {
      return const SizedBox.expand();
    }
    if (pages.length == 1) {
      final int pageIndex = pages.first;
      final ReaderPageImageData? imageData = _imageAt(pageIndex);
      if (imageData == null) {
        return const SizedBox.expand();
      }
      final Widget page = _zoomPage(
        imageData: imageData,
        alignment: rtl ? Alignment.centerLeft : Alignment.centerRight,
        enableCrossfade: enableCrossfade,
      );
      return Row(
        children: rtl
            ? <Widget>[
                const Expanded(child: SizedBox.shrink()),
                Expanded(child: page),
              ]
            : <Widget>[
                Expanded(child: page),
                const Expanded(child: SizedBox.shrink()),
              ],
      );
    }
    final ReaderPageImageData? firstImage = _imageAt(pages.first);
    final ReaderPageImageData? secondImage = _imageAt(pages.last);
    // LTR: first on left; RTL: first on right.
    final Widget firstSlot = firstImage == null
        ? const SizedBox.shrink()
        : _zoomPage(
            imageData: firstImage,
            alignment: rtl ? Alignment.centerLeft : Alignment.centerRight,
            enableCrossfade: enableCrossfade,
          );
    final Widget secondSlot = secondImage == null
        ? const SizedBox.shrink()
        : _zoomPage(
            imageData: secondImage,
            alignment: rtl ? Alignment.centerRight : Alignment.centerLeft,
            enableCrossfade: enableCrossfade,
          );
    return Row(
      children: rtl
          ? <Widget>[
              Expanded(child: secondSlot),
              Expanded(child: firstSlot),
            ]
          : <Widget>[
              Expanded(child: firstSlot),
              Expanded(child: secondSlot),
            ],
    );
  }

  Widget _zoomPage({
    required ReaderPageImageData imageData,
    required Alignment alignment,
    required bool enableCrossfade,
  }) {
    return ReaderZoomPageSlot(
      mode: zoomMode,
      child: ReaderImageItem(
        sessionKey: sessionKey,
        imageData: imageData,
        slotLogicalWidth: slotLogicalWidth,
        alignment: alignment,
        fit: readerZoomBoxFit(zoomMode),
        enableCrossfade: enableCrossfade,
      ),
    );
  }

  ReaderPageImageData? _imageAt(int oneBasedPageIndex) {
    final int index = oneBasedPageIndex - 1;
    if (index < 0 || index >= imageList.length) {
      return null;
    }
    return imageList[index];
  }
}
