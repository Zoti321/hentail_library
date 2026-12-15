import 'package:flutter/material.dart';
import 'package:hentai_library/features/library_admin/application/library_sync_exception.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/presentation/l10n/library_admin_l10n.dart';

/// Finished silent Library sync outcome for shell-global snackbar copy.
typedef LibraryScanCompletion = ({
  bool cancelled,
  String? error,
  ScanMode scanMode,
  SyncLibraryProgress? progress,
  bool fromStartup,
  bool imageSetCatalog,
});

enum _LibraryScanToastKind { cancelled, error, warning, success }

/// Whether a controller transition should surface a silent-scan completion snackbar.
bool shouldShowLibraryScanCompletionToast({
  required bool? previousSilent,
  required bool? previousRunning,
  required bool nextRunning,
}) {
  if (previousSilent != true) {
    return false;
  }
  return previousRunning == true && !nextRunning;
}

_LibraryScanToastKind _kindFor(LibraryScanCompletion completion) {
  if (completion.cancelled) {
    return _LibraryScanToastKind.cancelled;
  }
  final String? error = completion.error;
  if (error != null && error.isNotEmpty) {
    return _LibraryScanToastKind.error;
  }
  final String? warning = completion.progress?.errorMessage;
  if (warning != null && warning.isNotEmpty) {
    return _LibraryScanToastKind.warning;
  }
  return _LibraryScanToastKind.success;
}

String libraryScanCompletionMessage(
  AppLocalizations l10n,
  LibraryScanCompletion completion,
) {
  if (completion.imageSetCatalog) {
    return _imageSetScanCompletionMessage(l10n, completion);
  }
  return switch (_kindFor(completion)) {
    _LibraryScanToastKind.cancelled => l10n.libraryScanCancelledToast,
    _LibraryScanToastKind.error =>
      isStaleSyncPlan(completion.error!)
          ? l10n.syncPlanStale
          : completion.error!,
    _LibraryScanToastKind.warning => completion.progress!.errorMessage!,
    _LibraryScanToastKind.success => l10n.libraryScanSuccessToast(
      mode: completion.scanMode,
      progress: completion.progress,
      fromStartup: completion.fromStartup,
    ),
  };
}

String _imageSetScanCompletionMessage(
  AppLocalizations l10n,
  LibraryScanCompletion completion,
) {
  return switch (_kindFor(completion)) {
    _LibraryScanToastKind.cancelled => l10n.imageSetLibrarySyncCancelled,
    _LibraryScanToastKind.error => l10n.imageSetLibrarySyncFailed(
      completion.error!,
    ),
    _LibraryScanToastKind.warning => l10n.imageSetLibrarySyncWarning(
      completion.progress!.errorMessage!,
    ),
    _LibraryScanToastKind.success => l10n.imageSetLibrarySyncSuccess(
      completion.progress?.addedCount ?? 0,
      completion.progress?.removedCount ?? 0,
    ),
  };
}

void showLibraryScanCompletionToast(
  BuildContext context,
  LibraryScanCompletion completion,
) {
  final String message = libraryScanCompletionMessage(context.l10n, completion);
  showAppSnackbar(
    context,
    message: message,
    duration: const Duration(milliseconds: 4000),
  );
}
