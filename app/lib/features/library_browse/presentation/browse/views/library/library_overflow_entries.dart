import 'package:flutter/material.dart';
import 'package:hentai_library/shared/application/product_ui_flags.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_comics_providers.dart';
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/features/comic_collection/public.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/publication_date_recognition/public/widgets.dart';

List<M3EMenuNode> buildLibraryOverflowEntries({
  required BuildContext context,
  required WidgetRef ref,
  required ({bool running, LibrarySyncRowStatus status, bool all}) sync,
  required bool showSelectionEntry,
}) {
  final AppLocalizations l10n = context.l10n;
  if (sync.status == LibrarySyncRowStatus.syncing) {
    return <M3EMenuNode>[
      M3EMenuEntry(
        label: sync.all ? l10n.libraryCancelSyncRun : l10n.libraryCancelScan,
        leading: const Icon(Icons.close),
        onPressed: () => ref.read(cancelLibraryScanCommandProvider)(),
      ),
    ];
  }
  final String? browseLibraryId = ref.read(browseLibraryIdProvider);
  final bool comicLibrary = () {
    if (browseLibraryId == null) {
      return false;
    }
    final LocalLibrary? library = ref
        .read(librariesStateProvider)
        .asData
        ?.value
        .findById(browseLibraryId);
    return library != null && isComicLibrary(library);
  }();
  M3EMenuNode scanEntry(ScanMode mode, String label, IconData icon) {
    if (sync.running) {
      return disabledLibrarySyncEntry(
        label: label,
        leading: Icon(icon),
        reason: sync.status == LibrarySyncRowStatus.queued
            ? l10n.librarySyncQueued
            : l10n.librarySyncBlocked,
      );
    }
    return M3EMenuEntry(
      label: label,
      leading: Icon(icon),
      onPressed: () async {
        if (browseLibraryId != null) {
          await ref
              .read(libraryManagementCommandsProvider)
              .scanLibrary(context, browseLibraryId, mode: mode);
        }
      },
    );
  }

  return <M3EMenuNode>[
    M3EMenuEntry(
      label: l10n.libraryRefresh,
      leading: const Icon(Icons.refresh),
      onPressed: () => ref.read(libraryRefreshActionProvider).call(),
    ),
    if (showSelectionEntry)
      M3EMenuEntry(
        label: l10n.catalogSelectionEnter,
        leading: const Icon(Icons.checklist),
        onPressed: () => ref.read(catalogSelectionProvider.notifier).enter(),
      ),
    if (kComicCollectionUiEnabled && comicLibrary && browseLibraryId != null)
      M3EMenuEntry(
        label: l10n.comicCollectionOverflowEntry,
        leading: const Icon(Icons.collections_bookmark_outlined),
        onPressed: () {
          Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (BuildContext context) =>
                  LibraryCollectionsPage(libraryId: browseLibraryId),
            ),
          );
        },
      ),
    scanEntry(ScanMode.incremental, l10n.libraryScan, Icons.manage_search),
    if (comicLibrary && browseLibraryId != null)
      M3EMenuEntry(
        label: l10n.publicationRecognitionTitle,
        leading: const Icon(Icons.document_scanner_outlined),
        onPressed: () => openPublicationDateRecognition(
          context: context,
          ref: ref,
          libraryId: browseLibraryId,
          supported:
              ref
                  .read(librariesStateProvider)
                  .asData
                  ?.value
                  .findById(browseLibraryId)
                  ?.kind ==
              'local',
        ),
      ),
    scanEntry(ScanMode.full, l10n.libraryDeepScan, Icons.travel_explore),
  ];
}
