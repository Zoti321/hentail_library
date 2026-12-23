import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hentai_library/features/library_admin/application/library_sync_exception.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_plan_port.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_sync_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/views/sync_plan/sync_plan_review_dialog.dart';
import 'package:hentai_library/features/library_admin/public/providers/library_admin_state_providers.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Closing either dialog leaves the process-owned plan available on Home.
Future<void> reviewSyncPlanAndScan({
  required BuildContext context,
  required Ref ref,
  required String libraryId,
  ScanMode mode = ScanMode.incremental,
}) async {
  final library = ref
      .read(librariesStateProvider)
      .asData
      ?.value
      .findById(libraryId);
  if (library == null || !context.mounted) return;
  if (isImageSetLibrary(library)) {
    await ref.read(startLibraryScanCommandProvider)(
      mode: mode,
      targetLibraryId: libraryId,
      silent: true,
    );
    return;
  }
  final port = ref.read(librarySyncPlanPortProvider);
  SyncPlanKey? current;
  try {
    if (isLocalLibrary(library)) {
      await ref.read(localFilesystemAccessProvider)();
    }
    if (!context.mounted || !ref.mounted) return;
    final status = port.ensure(libraryId, mode);
    final key = status.key;
    current = key;
    if (status.phase == SyncPlanPhase.generating) {
      final result = await LabDialogPresenter.showBasic<SyncPlanStatus>(
        context,
        dialog: _GeneratingPlan(port: port, initial: status),
      );
      if (!context.mounted || result == null) return;
      if (result.phase == SyncPlanPhase.failed) {
        showAppSnackbar(
          context,
          message: syncPlanError(context, result.message!),
        );
        return;
      }
      if (result.phase != SyncPlanPhase.ready) return;
    }
    final resolved = await port.read(key);
    if (!context.mounted || !ref.mounted) return;
    if (resolved.isEmptyPlan) {
      port.discard(key);
      showAppSnackbar(context, message: context.l10n.syncPlanEmpty);
      return;
    }
    final bool confirmed = await showSyncPlanReviewDialog(
      context: context,
      plan: resolved,
      previewCover: ref.read(syncPlanCoverPreviewProvider),
      onConfirmPair:
          ({required String fromComicId, required String toComicId}) =>
              port.confirmPathMigration(
                libraryId: libraryId,
                fromComicId: fromComicId,
                toComicId: toComicId,
              ),
      onRejectPair:
          ({required String fromComicId, required String toComicId}) =>
              port.rejectPathMigration(
                libraryId: libraryId,
                fromComicId: fromComicId,
                toComicId: toComicId,
              ),
    );

    if (confirmed) await port.apply(key);
  } on Object catch (error) {
    final message = appErrorMessage(error);
    if (current != null && isStaleSyncPlan(message)) {
      port.discard(current);
    }
    if (context.mounted && error is! ReportedSyncFailure) {
      showAppSnackbar(context, message: syncPlanError(context, message));
    }
  }
}

String syncPlanError(BuildContext context, String message) {
  if (isStaleSyncPlan(message)) return context.l10n.syncPlanStale;
  if (message.contains('sync_plan_busy')) {
    return context.l10n.librarySyncBlocked;
  }
  return message;
}

class _GeneratingPlan extends StatefulWidget {
  const _GeneratingPlan({required this.port, required this.initial});
  final LibrarySyncPlanPort port;
  final SyncPlanStatus initial;
  @override
  State<_GeneratingPlan> createState() => _GeneratingPlanState();
}

class _GeneratingPlanState extends State<_GeneratingPlan> {
  late final StreamSubscription<List<SyncPlanStatus>> _subscription;
  @override
  void initState() {
    super.initState();
    _subscription = widget.port.watch().listen((statuses) {
      final current = statuses
          .where((s) => s.key == widget.initial.key)
          .firstOrNull;
      if (current?.phase != SyncPlanPhase.generating &&
          mounted &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(current);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  void _cancelPlan() {
    widget.port.cancel(widget.initial.key);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return M3EDialog(
      title: l10n.syncPlanReviewLoading,
      content: Text(l10n.syncPlanReopen),
      actions: [
        DialogActionBar(
          onCancel: _cancelPlan,
          cancelLabel: l10n.syncPlanCancel,
          onConfirm: () => Navigator.of(context).pop(),
          confirmLabel: l10n.syncPlanBackground,
        ),
      ],
    );
  }
}
