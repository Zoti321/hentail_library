import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/viewer/dual/dual_paged_viewer.dart';
import 'package:hentai_library/features/reader/presentation/viewer/paged/paged_viewer.dart';
import 'package:hentai_library/features/reader/presentation/viewer/reader_viewer_controller.dart';
import 'package:hentai_library/features/reader/presentation/viewer/webtoon/webtoon_viewer.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Host that swaps viewer implementations without remounting the shell.
///
/// Owns one [ReaderViewerController] for Mihon-style [moveToPage] after mode
/// changes. Leaf viewers attach their align callback on mount.
///
/// Session [currentIndex] remains the page truth — callers must pass
/// `initialPage: currentIndex - 1` so remount seeds the navigated page.
class ReaderViewportHost extends HookConsumerWidget {
  const ReaderViewportHost({
    super.key,
    required this.viewKey,
    required this.comicId,
    required this.incognito,
    this.startFromFirstPage = false,
    required this.initialPage,
    required this.readingMode,
    this.onRequestNextPage,
    this.onRequestPrevPage,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
  final bool incognito;
  final bool startFromFirstPage;
  final int initialPage;
  final ReadingMode readingMode;
  final Future<void> Function()? onRequestNextPage;
  final Future<void> Function()? onRequestPrevPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReaderViewerController controller = useMemoized(
      ReaderViewerController.new,
    );
    useEffect(() {
      return controller.dispose;
    }, <Object?>[controller]);

    // After setReadingMode remaps currentIndex, ask the active leaf to align.
    ref.listen<ReadingMode?>(
      readerViewModelProvider(viewKey).select(
        (AsyncValue<ReaderUiState> value) => value.asData?.value.readingMode,
      ),
      (ReadingMode? previous, ReadingMode? next) {
        if (previous == null || next == null || previous == next) {
          return;
        }
        final int? index = ref
            .read(readerViewModelProvider(viewKey))
            .asData
            ?.value
            .currentIndex;
        if (index == null) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          controller.moveToPage(index);
        });
      },
    );

    // Key only the leaf viewer so PageController / SPL reset cleanly, while
    // host + shell prefetch listener stay alive across mode switches.
    if (readingMode.isWebtoon) {
      return KeyedSubtree(
        key: const ValueKey<ReadingMode>(ReadingMode.webtoon),
        child: WebtoonViewer(
          viewKey: viewKey,
          comicId: comicId,
          viewerController: controller,
        ),
      );
    }
    if (readingMode.isDualPageMode) {
      return KeyedSubtree(
        key: const ValueKey<ReadingMode>(ReadingMode.dualPage),
        child: DualPagedViewer(
          viewKey: viewKey,
          comicId: comicId,
          readingMode: readingMode,
          initialPage: initialPage,
          viewerController: controller,
          onRequestNextPage: onRequestNextPage,
          onRequestPrevPage: onRequestPrevPage,
        ),
      );
    }
    return KeyedSubtree(
      key: const ValueKey<ReadingMode>(ReadingMode.paged),
      child: PagedViewer(
        viewKey: viewKey,
        comicId: comicId,
        initialPage: initialPage,
        viewerController: controller,
        onRequestNextPage: onRequestNextPage,
        onRequestPrevPage: onRequestPrevPage,
      ),
    );
  }
}
