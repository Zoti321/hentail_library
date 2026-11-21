import 'package:flutter/material.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_preferences.dart';
import 'package:hentai_library/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:hentai_library/features/reader/presentation/session/reader_session_bindings.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_page_aspect_ratios.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/widgets/reader_image_item.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_page_crossfade_policy.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_constants.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_kernel.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_pages.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_viewport_prefetch_binder.dart';
import 'package:hentai_library/features/reader/presentation/widgets/viewport/reader_zoom_layout.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class PagedViewport extends HookConsumerWidget {
  const PagedViewport({
    super.key,
    required this.viewKey,
    required this.comicId,
    required this.initialPage,
    required this.preferredPageIndex,
    this.onRequestNextPage,
    this.onRequestPrevPage,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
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
    final String? sessionKey = ref.watch(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) =>
            value.asData?.value.sessionKey,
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
    final bool reversePages =
        prefs.pageReadingDirection == PageReadingDirection.rightToLeft;
    final double slotLogicalWidth = readerPagedSlotLogicalWidth(
      MediaQuery.sizeOf(context).width,
    );

    return ReaderPagedViewportKernel(
      viewKey: viewKey,
      comicId: comicId,
      totalPages: totalPages,
      imageList: imageList,
      initialPage: initialPage,
      initialItemIndex: initialPage,
      preferredPageIndex: preferredPageIndex,
      itemCount: imageList.length,
      itemIndexForPage: (int pageOneBased) => pageOneBased - 1,
      pageForItemIndex: (int itemIndex) => itemIndex + 1,
      slotLogicalWidth: slotLogicalWidth,
      reverse: reversePages,
      itemBuilder:
          (
            BuildContext context,
            int index,
            String sessionKey,
            List<ReaderPageImageData> imageList,
            double slotLogicalWidth,
          ) {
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
            return ReaderZoomPageSlot(
              mode: zoomMode,
              aspectRatio: resolvedAspect,
              child: ReaderImageItem(
                sessionKey: sessionKey,
                imageData: imageData,
                slotLogicalWidth: slotLogicalWidth,
                fit: readerZoomBoxFit(zoomMode),
                enableCrossfade: readerPageCrossfadeEnabled(
                  reduceMotion: MediaQuery.disableAnimationsOf(context),
                ),
              ),
            );
          },
      prefetchBinder: ReaderViewportPrefetchBinder(
        viewKey: viewKey,
        comicId: comicId,
        totalPages: totalPages,
        slotLogicalWidth: slotLogicalWidth,
        imageList: imageList,
      ),
      fallback: resolvedPages is ReaderViewportPagesReady
          ? null
          : ReaderViewportPagesFeedback(pages: resolvedPages),
      onRequestNextPage: onRequestNextPage,
      onRequestPrevPage: onRequestPrevPage,
    );
  }
}
