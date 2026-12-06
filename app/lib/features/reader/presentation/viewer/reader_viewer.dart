import 'package:flutter/widgets.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:hentai_library/features/reader/presentation/viewer/reader_viewer_controller.dart';

/// Immutable model the shell passes into a [ReaderViewer] implementation.
class ReaderViewerModel {
  const ReaderViewerModel({
    required this.viewKey,
    required this.comicId,
    required this.readingMode,
    required this.seedPageZeroBased,
    required this.controller,
    this.onRequestNextPage,
    this.onRequestPrevPage,
  });

  final ReaderViewModelKey viewKey;
  final String comicId;
  final ReadingMode readingMode;

  /// PageController / list seed (0-based), always derived from session
  /// [ReaderUiState.currentIndex].
  final int seedPageZeroBased;
  final ReaderViewerController controller;
  final Future<void> Function()? onRequestNextPage;
  final Future<void> Function()? onRequestPrevPage;
}

/// Pluggable viewer (Mihon Viewer equivalent): paged / dual / webtoon.
abstract interface class ReaderViewer {
  Widget buildViewer(BuildContext context, ReaderViewerModel model);
}
