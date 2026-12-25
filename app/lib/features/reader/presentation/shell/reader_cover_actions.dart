import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_view_model.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_cover_editor_notifier.dart';
import 'package:eromi/features/reader/domain/reader_comic_ref.dart';

import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 以当前阅读页为封面的页码（0 基）。
int readerCoverPageIndex(int currentIndex) =>
    (currentIndex - 1).clamp(0, 1 << 30);

/// Page-image menus already carry the original zero-based page index.
Future<void> setReaderPageCover(
  BuildContext context,
  ProviderContainer container, {
  required ReaderComicRef comic,
  required int pageIndex,
  required AppLocalizations l10n,
  String? seriesId,
}) {
  return _runCoverWrite(
    context,
    action: () {
      final editor = container.read(readerCoverEditorProvider.notifier);
      return seriesId == null
          ? editor.setComicCover(comic, pageIndex: pageIndex)
          : editor.setSeriesCover(seriesId, comic, pageIndex: pageIndex);
    },
    successMessage: seriesId == null
        ? l10n.readerComicCoverSet
        : l10n.readerSeriesCoverSet,
    failureMessage: seriesId == null
        ? (error) => l10n.readerComicCoverSetFailed('$error')
        : (error) => l10n.readerSeriesCoverSetFailed('$error'),
  );
}

/// 将当前页设为漫画封面。
Future<void> setComicCoverFromReader(
  BuildContext context,
  WidgetRef ref, {
  required ReaderViewModelKey viewKey,
  required AppLocalizations l10n,
}) {
  return _runCoverAction(
    context,
    ref,
    viewKey: viewKey,
    notStateReadyMessage: l10n.readerStateNotReady,
    action: (ReaderUiState state) {
      final comic = state.comic;
      if (comic == null) {
        throw StateError('Comic cover requires a Comic Read session');
      }
      return ref
          .read(readerCoverEditorProvider.notifier)
          .setComicCover(
            comic,
            pageIndex: readerCoverPageIndex(state.currentIndex),
          );
    },
    successMessage: l10n.readerComicCoverSet,
    failureMessage: (Object error) => l10n.readerComicCoverSetFailed('$error'),
  );
}

/// 将当前页设为所属系列的封面。
Future<void> setSeriesCoverFromReader(
  BuildContext context,
  WidgetRef ref, {
  required ReaderViewModelKey viewKey,
  required String seriesId,
  required AppLocalizations l10n,
}) {
  return _runCoverAction(
    context,
    ref,
    viewKey: viewKey,
    notStateReadyMessage: l10n.readerStateNotReady,
    action: (ReaderUiState state) {
      final comic = state.comic;
      if (comic == null) {
        throw StateError('Series cover requires a Comic Read session');
      }
      return ref
          .read(readerCoverEditorProvider.notifier)
          .setSeriesCover(
            seriesId.trim(),
            comic,
            pageIndex: readerCoverPageIndex(state.currentIndex),
          );
    },
    successMessage: l10n.readerSeriesCoverSet,
    failureMessage: (Object error) => l10n.readerSeriesCoverSetFailed('$error'),
  );
}

Future<void> _runCoverAction(
  BuildContext context,
  WidgetRef ref, {
  required ReaderViewModelKey viewKey,
  required String notStateReadyMessage,
  required Future<void> Function(ReaderUiState state) action,
  required String successMessage,
  required String Function(Object error) failureMessage,
}) async {
  final ReaderUiState? state = ref
      .read(readerViewModelProvider(viewKey))
      .asData
      ?.value;
  if (state == null) {
    showInfoSnackbar(context, notStateReadyMessage);
    return;
  }
  await _runCoverWrite(
    context,
    action: () => action(state),
    successMessage: successMessage,
    failureMessage: failureMessage,
  );
}

Future<void> _runCoverWrite(
  BuildContext context, {
  required Future<void> Function() action,
  required String successMessage,
  required String Function(Object error) failureMessage,
}) async {
  try {
    await action();
    if (context.mounted) {
      showSuccessSnackbar(context, successMessage);
    }
  } on Object catch (error) {
    if (context.mounted) {
      showErrorSnackbar(context, failureMessage(error));
    }
  }
}
