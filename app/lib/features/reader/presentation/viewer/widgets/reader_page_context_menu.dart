import 'dart:async';

import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/reader/domain/read_session_subject.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';
import 'package:eromi/features/reader/application/copy_page_image_use_case.dart';
import 'package:eromi/features/reader/presentation/providers/page_image_copy_providers.dart';
import 'package:eromi/features/reader/presentation/shell/reader_cover_actions.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:eromi/features/reader/presentation/view_models/series_reader_provider.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:eromi/shared/domain/clipboard_image_port.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// The active viewport lifetime survives page turns, but ends on Reader exit.
class ReaderPageMenuScope extends InheritedWidget {
  const ReaderPageMenuScope({
    super.key,
    required this.viewKey,
    required super.child,
  });

  final ReaderViewModelKey viewKey;

  @override
  bool updateShouldNotify(ReaderPageMenuScope oldWidget) =>
      oldWidget.viewKey != viewKey;
}

/// Shared right-click / long-press trigger; releasing a press never selects.
class ReaderPageContextMenuRegion extends ConsumerStatefulWidget {
  const ReaderPageContextMenuRegion({
    super.key,
    required this.sessionKey,
    required this.archivePageIndex,
    required this.child,
  });

  final String sessionKey;
  final int archivePageIndex;
  final Widget child;

  @override
  ConsumerState<ReaderPageContextMenuRegion> createState() =>
      _ReaderPageContextMenuRegionState();
}

class _ReaderPageContextMenuRegionState
    extends ConsumerState<ReaderPageContextMenuRegion> {
  bool _menuOpen = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onSecondaryTapUp: (details) =>
        unawaited(_showContextMenu(details.globalPosition)),
    onLongPressStart: (details) =>
        unawaited(_showContextMenu(details.globalPosition)),
    child: widget.child,
  );

  Future<void> _showContextMenu(Offset position) async {
    if (_menuOpen) return;
    final scope = context
        .getElementForInheritedWidgetOfExactType<ReaderPageMenuScope>();
    if (scope == null) return;
    final viewKey = (scope.widget as ReaderPageMenuScope).viewKey;
    final state = ref.read(readerViewModelProvider(viewKey)).asData?.value;
    if (state == null || state.sessionKey != widget.sessionKey) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final target = _PageMenuTarget(
      scope: scope,
      route: ModalRoute.of(context),
      container: container,
      viewKey: viewKey,
      subject: state.subject,
      comic: state.comic,
      pageIndex: widget.archivePageIndex,
      seriesId: _currentSeriesId(container, viewKey),
    );
    final l10n = context.l10n;
    _menuOpen = true;
    try {
      await showPointerContextMenu<void>(
        context: context,
        globalPosition: position,
        children: <M3EMenuNode>[
          M3EMenuEntry(
            label: l10n.readerCopyPageImage,
            leading: const Icon(Symbols.content_copy),
            onPressed: () => unawaited(target.copyImage()),
          ),
          if (state.capabilities.coverActions && target.hasComicIdentity) ...[
            M3EMenuEntry(
              label: l10n.readerSetThisPageComicCover,
              leading: const Icon(Symbols.image),
              onPressed: () => unawaited(target.setCover()),
            ),
            if (target.seriesId != null)
              M3EMenuEntry(
                label: l10n.readerSetThisPageSeriesCover,
                leading: const Icon(Symbols.collections),
                onPressed: () => unawaited(target.setCover(series: true)),
              ),
          ],
        ],
      );
    } finally {
      _menuOpen = false;
    }
  }
}

String? _currentSeriesId(
  ProviderContainer container,
  ReaderViewModelKey viewKey,
) {
  final capabilities = container
      .read(readerViewModelProvider(viewKey))
      .asData
      ?.value
      .capabilities;
  if (capabilities?.seriesNavigation != true) return null;
  final id = container
      .read(
        readSessionContextForReaderProvider(
          comicId: viewKey.sessionKey,
          incognito: viewKey.incognito,
          startFromFirstPage: viewKey.startFromFirstPage,
        ),
      )
      .asData
      ?.value
      .seriesId
      ?.trim();
  return id == null || id.isEmpty ? null : id;
}

/// Commands use this immutable hit, never a later current-page indicator.
class _PageMenuTarget {
  _PageMenuTarget({
    required this.scope,
    required this.route,
    required this.container,
    required this.viewKey,
    required this.subject,
    required this.comic,
    required this.pageIndex,
    required this.seriesId,
  });

  final InheritedElement scope;
  final ModalRoute<dynamic>? route;
  final ProviderContainer container;
  final ReaderViewModelKey viewKey;
  final ReadSessionSubject subject;
  final ReaderComicRef? comic;
  final int pageIndex;
  final String? seriesId;
  bool _selected = false;

  bool get hasComicIdentity =>
      comic != null &&
      comic!.comicId.trim().isNotEmpty &&
      comic!.comicId == subject.sessionKey;

  bool isCurrent() {
    if (!scope.mounted ||
        (route != null && !route!.isCurrent) ||
        (scope.widget as ReaderPageMenuScope).viewKey != viewKey) {
      return false;
    }
    final current = container
        .read(readerViewModelProvider(viewKey))
        .asData
        ?.value;
    return current != null &&
        identical(current.subject, subject) &&
        identical(current.comic, comic) &&
        pageIndex >= 0 &&
        pageIndex < current.totalPages;
  }

  Future<void> copyImage() async {
    if (_selected || !isCurrent()) return;
    _selected = true;
    final l10n = scope.l10n;
    try {
      await container
          .read(copyPageImageUseCaseProvider)
          .execute(
            sessionKey: viewKey.sessionKey,
            archivePageIndex: pageIndex,
            isTargetValid: isCurrent,
          );
      if (isCurrent()) {
        showSuccessSnackbar(scope, l10n.readerCopyPageImageSuccess);
      }
    } on CopyPageImageException catch (error) {
      if (isCurrent()) {
        showErrorSnackbar(
          scope,
          error.cause is ImageClipboardUnsupported
              ? l10n.imageClipboardUnsupported
              : l10n.imageCopyFailed,
        );
      }
    } on Object {
      if (isCurrent()) showErrorSnackbar(scope, l10n.imageCopyFailed);
    }
  }

  Future<void> setCover({bool series = false}) async {
    if (_selected || !isCurrent() || !hasComicIdentity) return;
    final current = container
        .read(readerViewModelProvider(viewKey))
        .requireValue;
    if (!current.capabilities.coverActions ||
        (series &&
            (seriesId == null ||
                _currentSeriesId(container, viewKey) != seriesId))) {
      return;
    }
    _selected = true;
    await setReaderPageCover(
      scope,
      container,
      comic: comic!,
      pageIndex: pageIndex,
      seriesId: series ? seriesId : null,
      l10n: scope.l10n,
    );
  }
}
