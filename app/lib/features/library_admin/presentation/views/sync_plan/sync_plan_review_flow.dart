import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_plan_port.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_sync_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/views/sync_plan/sync_plan_review_dialog.dart';
import 'package:hentai_library/features/library_admin/public/providers/library_admin_state_providers.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// Preview comic sync plan, gate ambiguous pairs, then start Library sync.
///
/// Image set libraries and missing libraries skip review and sync directly.
Future<void> reviewSyncPlanAndScan({
  required BuildContext context,
  required Ref ref,
  required String libraryId,
  ScanMode mode = ScanMode.incremental,
}) async {
  final LocalLibrary? library = _findLibrary(ref, libraryId);
  if (library == null || isImageSetLibrary(library)) {
    await ref.read(startLibraryScanCommandProvider)(
      mode: mode,
      targetLibraryId: libraryId,
      silent: true,
    );
    return;
  }

  if (!context.mounted) {
    return;
  }

  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            content: Row(
              children: <Widget>[
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 16),
                Expanded(child: Text(dialogContext.l10n.syncPlanReviewLoading)),
              ],
            ),
          ),
        );
      },
    ),
  );

  LibrarySyncCandidatePlan? plan;
  Object? previewError;
  try {
    final LibrarySyncPlanPort port = ref.read(librarySyncPlanPortProvider);
    plan = await port.preview(libraryId: libraryId);
  } on Object catch (error) {
    previewError = error;
  }

  if (!context.mounted) {
    return;
  }
  Navigator.of(context, rootNavigator: true).pop();

  if (previewError != null) {
    if (context.mounted) {
      showAppSnackbar(context, message: appErrorMessage(previewError));
    }
    return;
  }

  final LibrarySyncCandidatePlan resolved = plan!;
  final LibrarySyncPlanPort port = ref.read(librarySyncPlanPortProvider);
  final bool confirmed = await showSyncPlanReviewDialog(
    context: context,
    plan: resolved,
    onConfirmPair:
        ({required String fromComicId, required String toComicId}) =>
            port.confirmPathMigration(
              libraryId: libraryId,
              fromComicId: fromComicId,
              toComicId: toComicId,
            ),
    onRejectPair: ({required String fromComicId, required String toComicId}) =>
        port.rejectPathMigration(
          libraryId: libraryId,
          fromComicId: fromComicId,
          toComicId: toComicId,
        ),
  );

  if (!confirmed || !context.mounted) {
    return;
  }

  await ref.read(startLibraryScanCommandProvider)(
    mode: mode,
    targetLibraryId: libraryId,
    silent: true,
  );
}

LocalLibrary? _findLibrary(Ref ref, String libraryId) {
  final LibrariesState? state = ref.read(librariesStateProvider).asData?.value;
  if (state == null) {
    return null;
  }
  for (final LocalLibrary library in state.libraries) {
    if (library.libraryId == libraryId) {
      return library;
    }
  }
  return null;
}
