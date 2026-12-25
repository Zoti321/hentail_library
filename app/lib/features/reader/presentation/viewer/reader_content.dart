import 'package:flutter/material.dart';
import 'package:eromi/features/reader/domain/reading_mode.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:eromi/features/reader/presentation/viewer/reader_viewer_host.dart';
import 'package:eromi/features/reader/presentation/viewer/widgets/reader_page_context_menu.dart';

/// Thin shell→viewer bridge. Keeps the host mounted across mode switches.
class ReaderContent extends StatelessWidget {
  const ReaderContent({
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
  Widget build(BuildContext context) {
    return ReaderPageMenuScope(
      viewKey: viewKey,
      child: ReaderViewportHost(
        viewKey: viewKey,
        comicId: comicId,
        incognito: incognito,
        startFromFirstPage: startFromFirstPage,
        initialPage: initialPage,
        readingMode: readingMode,
        onRequestNextPage: onRequestNextPage,
        onRequestPrevPage: onRequestPrevPage,
      ),
    );
  }
}
