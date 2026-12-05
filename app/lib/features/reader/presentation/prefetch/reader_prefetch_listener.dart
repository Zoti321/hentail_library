import 'package:flutter/material.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/spread/spread_table.dart';
import 'package:hentai_library/features/reader/presentation/prefetch/reader_prefetch_hook.dart';
import 'package:hentai_library/features/reader/presentation/session/reader_session_bindings.dart';
import 'package:hentai_library/features/reader/presentation/view_models/read_session_page_data.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_viewport_constants.dart';
import 'package:hentai_library/features/reader/presentation/viewer/widgets/reader_viewport_pages.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Shell-owned prefetch — independent of chrome visibility and viewer remounts.
///
/// Watches session [currentIndex] / mode and warms the Komga-style neighbor
/// window. Viewers no longer embed a prefetch binder.
class ReaderPrefetchListener extends HookConsumerWidget {
  const ReaderPrefetchListener({
    super.key,
    required this.viewKey,
    required this.comicId,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ({int currentIndex, int totalPages, ReadingMode readingMode}) slice =
        ref.watch(
          readerViewModelProvider(viewKey)
              .select((AsyncValue<ReaderUiState> value) {
                final ReaderUiState? state = value.asData?.value;
                return (
                  currentIndex: state?.currentIndex ?? 1,
                  totalPages: state?.totalPages ?? 0,
                  readingMode: state?.readingMode ?? ReadingMode.paged,
                );
              }),
        );
    final ReaderViewportPages resolvedPages = resolveReaderViewportPages(
      ref.watch(comicImagesProvider(comicId: comicId)),
    );
    final List<ReaderPageImageData> imageList = switch (resolvedPages) {
      ReaderViewportPagesReady(:final List<ReaderPageImageData> pages) => pages,
      ReaderViewportPagesLoading() ||
      ReaderViewportPagesError() ||
      ReaderViewportPagesEmpty() => const <ReaderPageImageData>[],
    };
    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final double slotLogicalWidth = slice.readingMode.isDualPageMode
        ? readerDualPageSlotLogicalWidth(viewportWidth)
        : readerPagedSlotLogicalWidth(viewportWidth);

    final List<int> extras;
    if (slice.readingMode.isDualPageMode && slice.totalPages > 0) {
      final int currentSpread = SpreadTable.spreadIndexForPage(
        mode: slice.readingMode,
        totalPages: slice.totalPages,
        pageIndex: slice.currentIndex,
      );
      extras = <int>[
        ...SpreadTable.pagesInSpread(
          mode: slice.readingMode,
          totalPages: slice.totalPages,
          spreadIndex: currentSpread,
        ),
        if (currentSpread > 0)
          ...SpreadTable.pagesInSpread(
            mode: slice.readingMode,
            totalPages: slice.totalPages,
            spreadIndex: currentSpread - 1,
          ),
        ...SpreadTable.pagesInSpread(
          mode: slice.readingMode,
          totalPages: slice.totalPages,
          spreadIndex: currentSpread + 1,
        ),
      ];
    } else {
      extras = const <int>[];
    }

    useReaderPrefetchWindow(
      ref: ref,
      context: context,
      comicId: comicId,
      centerPageOneBased: slice.currentIndex,
      totalPages: slice.totalPages,
      slotLogicalWidth: slotLogicalWidth,
      imageList: imageList,
      extraPageIndexesOneBased: extras,
    );
    return const SizedBox.shrink();
  }
}
