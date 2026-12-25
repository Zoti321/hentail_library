import 'package:eromi/shared/application/logging/app_log.dart';
import 'package:eromi/features/library_admin/domain/local_library.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:eromi/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_series_filters_notifier.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_tab_page_size_notifier.dart';
import 'package:eromi/features/library_admin/presentation/view_models/comic_metadata_bulk_patch_controller.dart';
import 'package:eromi/features/library_admin/presentation/view_models/metadata_refresh_controller.dart';
import 'package:eromi/features/library_admin/presentation/view_models/scan_library_controller.dart';
import 'package:eromi/features/library_admin/domain/library_metadata_refresh_commands.dart';
import 'package:eromi/features/library_admin/domain/library_scan_commands.dart';
import 'package:eromi/features/library_admin/domain/sync_library_types.dart';
import 'package:eromi/features/library_admin/presentation/view_models/libraries_notifier.dart';
import 'package:eromi/features/library_admin/presentation/view_models/library_reorder_mode_notifier.dart';
import 'package:eromi/features/library_admin/domain/bulk_edit_comic_metadata_command.dart';
import 'package:eromi/features/library_admin/domain/library_commands.dart';
import 'package:eromi/shared/application/contracts/exit_library_reorder_command.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> Function(List<LocalLibrary>) createBrowsePreferencesMigration(
  Ref ref,
) => (libraries) async {
  final comics = ref.read(libraryBrowsePreferencesRepositoryProvider);
  final images = ref.read(imageSetBrowsePreferencesRepositoryProvider);
  // Run sequentially because a failed migration reloads the shared cache.
  try {
    await comics.migrateLegacy(
      libraries.where(isComicLibrary).map((l) => l.libraryId),
    );
  } finally {
    await images.migrateLegacy(
      libraries.where(isImageSetLibrary).map((l) => l.libraryId),
    );
  }
};

DeleteLibraryCommand createDeleteLibraryCommand(Ref ref) => (id) async {
  final comics = ref.read(libraryBrowsePreferencesRepositoryProvider);
  final images = ref.read(imageSetBrowsePreferencesRepositoryProvider);
  await ref.read(librariesProvider.notifier).deleteLibrary(id);
  if (ref.mounted && ref.read(libraryQueryIntentProvider.exists)) {
    ref.read(libraryQueryIntentProvider.notifier).forgetLibrary(id);
  }
  try {
    await Future.wait([comics.clearLibrary(id), images.reset(id)]);
  } catch (error, stackTrace) {
    // The Library is already deleted. Always discard its in-memory state.
    logError(
      AppLog.dataRepo('Library'),
      'Browse preference cleanup failed',
      error,
      stackTrace,
    );
  }
  if (!ref.mounted) return;
  ref.invalidate(libraryComicFiltersProvider(id));
  ref.invalidate(librarySeriesFiltersProvider(id));
  ref.invalidate(libraryTabPageSizeProvider(id));
  ref.invalidate(imageSetBrowsePreferencesProvider(id));
};

UpdateLibrarySidebarCommand createUpdateLibrarySidebarCommand(Ref ref) =>
    (placements) =>
        ref.read(librariesProvider.notifier).updateSidebarLayout(placements);
SubmitLibraryFormCommand createSubmitLibraryFormCommand(Ref ref) =>
    (form, {original}) => ref
        .read(librariesProvider.notifier)
        .submitLibraryForm(form, original: original);
ExitLibraryReorderCommand createExitLibraryReorderCommand(Ref ref) =>
    () => ref.read(libraryReorderModeProvider.notifier).exit();
BulkEditComicMetadataCommand createBulkEditComicMetadataCommand(Ref ref) =>
    ({required comicIds, required patch}) => ref
        .read(comicMetadataBulkPatchControllerProvider.notifier)
        .apply(comicIds: comicIds, patch: patch);
StartLibraryScanCommand createStartLibraryScanCommand(Ref ref) =>
    ({
      mode = ScanMode.incremental,
      syncAll = false,
      targetLibraryId,
      silent = false,
    }) => ref
        .read(scanLibraryControllerProvider.notifier)
        .start(
          mode: mode,
          syncAll: syncAll,
          targetLibraryId: targetLibraryId,
          silent: silent,
        );
CancelLibraryScanCommand createCancelLibraryScanCommand(Ref ref) =>
    () => ref.read(scanLibraryControllerProvider.notifier).cancel();
RefreshComicMetadataCommand createRefreshComicMetadataCommand(Ref ref) =>
    ({required comicId, required title}) => ref
        .read(metadataRefreshControllerProvider.notifier)
        .refreshComic(comicId: comicId, title: title);
RefreshSeriesMetadataCommand createRefreshSeriesMetadataCommand(Ref ref) =>
    ({required seriesId, required name}) => ref
        .read(metadataRefreshControllerProvider.notifier)
        .refreshSeries(seriesId: seriesId, name: name);
RefreshLibraryMetadataCommand createRefreshLibraryMetadataCommand(Ref ref) =>
    ({required libraryId, required name}) => ref
        .read(metadataRefreshControllerProvider.notifier)
        .refreshLibrary(libraryId: libraryId, name: name);
CancelMetadataRefreshCommand createCancelMetadataRefreshCommand(Ref ref) =>
    () => ref.read(metadataRefreshControllerProvider.notifier).cancel();
