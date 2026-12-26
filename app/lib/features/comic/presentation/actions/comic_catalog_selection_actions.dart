import 'package:flutter/material.dart';
import 'package:eromi/design-system/design_system.dart'
    show showSuccessSnackbar;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/shared/application/errors/app_exception.dart';
import 'package:eromi/features/comic/presentation/providers/comic_detail_providers.dart';
import 'package:eromi/features/comic/presentation/views/bulk_edit/chip_batch_editor.dart';
import 'package:eromi/features/comic_metadata/public/providers.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/features/comic/presentation/actions/comic_metadata_edit_presenters.dart';
import 'package:eromi/shared/ui/catalog/selection/catalog_selection_notifier.dart';
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/features/comic/domain/comic.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_metadata_bulk_patch_toasts.dart';

/// 多选批量编辑：读当前选择，逐条或批量走 owner 命令。
Future<void> openComicSelectionMetadataEditor(
  BuildContext context,
  WidgetRef ref,
) async {
  final CatalogSelectionState selection = ref.read(catalogSelectionProvider);
  if (selection.count == 0) {
    return;
  }
  await openComicMetadataEditorForIds(
    context,
    ref,
    selection.selectedIds.toList(growable: false),
    exitSelectionOnDone: true,
  );
}

Future<void> openComicMetadataEditorForIds(
  BuildContext context,
  WidgetRef ref,
  List<String> ids, {
  bool exitSelectionOnDone = false,
}) async {
  if (ids.isEmpty) {
    return;
  }
  if (ids.length == 1) {
    final Comic? comic = await ref.read(comicDetailProvider(ids.first).future);
    if (!context.mounted || comic == null) {
      return;
    }
    await showComicMetadataEdit(context: context, comic: comic);
    if (context.mounted && exitSelectionOnDone) {
      ref.read(catalogSelectionProvider.notifier).exit();
    }
    return;
  }

  final repository = ref.read(chipCatalogRepoProvider);
  final authors = ref.read(authorRepoProvider);
  final comics = ref.read(bulkEditComicsByIdsProvider(ids).future);
  final load = () async {
    final selected = await comics;
    final library = await repository.selectionLibraryId(ids.first);
    final baseline = await repository.readSelection(library, ids);
    final data = ChipBatchData(
      baseline: baseline,
      titles: {for (final comic in selected) comic.comicId: comic.title},
      catalogs: await repository.listCatalogs(),
      chips: await repository.listChips(),
      authors: {for (final a in await authors.listAll()) ?a.id: a.name},
    );
    return ChipBatchEditor(
      data: data,
      preview: (drafts) => repository.previewDrafts(library, baseline, drafts),
      save: (drafts, confirmed) async {
        await repository.applyDrafts(
          library,
          baseline,
          drafts,
          confirmed: confirmed,
        );
      },
    );
  }();
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => FutureBuilder(
      future: load,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return AlertDialog(
            content: Text(context.l10n.chipEditUnavailable),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(context.l10n.commonCancel),
              ),
            ],
          );
        }
        return snapshot.data ??
            const Center(child: CircularProgressIndicator());
      },
    ),
  );
  if (!context.mounted || saved != true) return;
  showSuccessSnackbar(context, context.l10n.commonSavedToast);
  if (exitSelectionOnDone) ref.read(catalogSelectionProvider.notifier).exit();
}

/// 批量 patch 写入与结果 toast（由 [openComicMetadataEditorForIds] 在 MD3E 面板确认后调用）。
Future<void> applyComicMetadataBulkPatchForComicIds(
  BuildContext context,
  WidgetRef ref, {
  required List<String> comicIds,
  required ComicMetadataBulkPatch patch,
  bool exitSelectionOnDone = false,
}) async {
  try {
    final ComicMetadataBulkPatchResult result = await ref.read(
      bulkEditComicMetadataCommandProvider,
    )(comicIds: comicIds, patch: patch);
    if (!context.mounted) {
      return;
    }
    showComicMetadataBulkPatchToast(context, result);
    if (exitSelectionOnDone) {
      ref.read(catalogSelectionProvider.notifier).exit();
    }
  } catch (err) {
    if (!context.mounted) {
      return;
    }
    if (err is AppException) {
      showErrorSnackbar(context, err);
    } else {
      showErrorSnackbar(context, AppException(err.toString()));
    }
  }
}
