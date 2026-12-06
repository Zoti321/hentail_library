import 'package:hentai_library/shared/presentation/providers/comic_return_series_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/shared/application/navigation/app_routes.dart';
import 'package:hentai_library/shared/ui/navigation/libraries_routes.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_delete_confirm_dialog.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library/library_form_dialog.dart';
import 'package:hentai_library/features/library_admin/presentation/views/sync_plan/sync_plan_review_flow.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/ui/contracts/library_browse_fallback_command.dart';
import 'package:hentai_library/design-system/design_system.dart';

/// 库管理 UI 流程，负责确认、反馈和导航。
///
/// shared UI 仅注入默认返回命令，保留清理上下文后回 Home 的顺序。
class _LibraryManagementAdapter implements LibraryManagementCommands {
  _LibraryManagementAdapter(this._ref);

  final Ref _ref;

  @override
  Future<void> addLocalLibrary(BuildContext context) => showLibraryFormDialog(
    context: context,
    mode: LibraryFormMode.createLocal,
  );

  @override
  Future<void> addImageSetLibrary(BuildContext context) =>
      showLibraryFormDialog(
        context: context,
        mode: LibraryFormMode.createImageSetLocal,
      );

  @override
  Future<void> addRemoteLibrary(BuildContext context) => showLibraryFormDialog(
    context: context,
    mode: LibraryFormMode.createRemote,
  );

  @override
  Future<void> editRemoteLibrary(BuildContext context, LocalLibrary library) {
    if (!isRemoteLibrary(library)) {
      return Future<void>.value();
    }
    return showLibraryFormDialog(
      context: context,
      mode: LibraryFormMode.edit,
      library: library,
    );
  }

  @override
  Future<void> editLibrarySettings(
    BuildContext context,
    LocalLibrary library,
  ) => showLibraryFormDialog(
    context: context,
    mode: LibraryFormMode.edit,
    library: library,
  );

  @override
  Future<void> deleteLibrary(
    BuildContext context,
    LocalLibrary library, {
    bool navigateAfter = true,
  }) async {
    final bool confirmed = await showHomeLibraryDeleteConfirmDialog(
      context: context,
      libraryDisplayName: localLibraryDisplayName(library),
    );
    if (!context.mounted || !confirmed) {
      return;
    }
    final String deletedId = library.libraryId;
    final String path = _ref.read(appNavigatorProvider).currentPath();
    final bool wasViewing = AppRoutes.libraryIdFromPath(path) == deletedId;

    await _ref.read(deleteLibraryCommandProvider)(deletedId);
    if (!context.mounted) {
      return;
    }
    showSuccessSnackbar(context, context.l10n.libraryRemovedToast);

    if (!navigateAfter || !wasViewing) {
      return;
    }
    _navigateAfterLibraryDeleted(context);
  }

  void _navigateAfterLibraryDeleted(BuildContext context) {
    final LibrariesState? state = _ref
        .read(librariesStateProvider)
        .asData
        ?.value;
    final List<LocalLibrary> remaining =
        state?.libraries ?? const <LocalLibrary>[];
    final AfterLibraryDeleteNavigation nav = afterLibraryDeleteNavigation(
      remainingLibraryIds: remaining
          .map((LocalLibrary library) => library.libraryId)
          .toList(),
    );
    _ref.read(appNavigatorProvider).goLocation(nav.goPath);
  }

  @override
  Future<void> openLibrary(BuildContext context, String libraryId) async {
    _ref.read(clearComicReturnSeriesCommandProvider)();
    if (!context.mounted) {
      return;
    }
    _ref.read(appNavigatorProvider).goLibrary(libraryId);
  }

  @override
  void goDefaultLibraryBrowse(BuildContext context) {
    _ref.read(clearComicReturnSeriesCommandProvider)();
    _ref.read(appNavigatorProvider).goHome();
  }

  @override
  Future<void> scanLibrary(
    BuildContext context,
    String libraryId, {
    ScanMode mode = ScanMode.incremental,
    bool navigate = false,
  }) async {
    if (navigate && context.mounted) {
      _ref.read(appNavigatorProvider).goLibrary(libraryId);
    }
    if (!context.mounted) {
      return;
    }
    await reviewSyncPlanAndScan(
      context: context,
      ref: _ref,
      libraryId: libraryId,
      mode: mode,
    );
  }

  @override
  Future<void> scanAllLibraries({ScanMode mode = ScanMode.incremental}) async {
    await _ref.read(startLibraryScanCommandProvider)(
      mode: mode,
      syncAll: true,
      silent: true,
    );
  }
}

LibraryManagementCommands createLibraryManagementCommands(Ref ref) =>
    _LibraryManagementAdapter(ref);

GoLibraryBrowseFallbackCommand createGoLibraryBrowseFallbackCommand(Ref ref) =>
    _LibraryManagementAdapter(ref).goDefaultLibraryBrowse;
