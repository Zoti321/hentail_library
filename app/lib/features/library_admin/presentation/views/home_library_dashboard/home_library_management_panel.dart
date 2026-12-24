import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/library_admin/public/providers/library_admin_state_providers.dart';
import 'package:eromi/features/library_admin/presentation/contracts/library_management_commands.dart';

import 'dart:async';

import 'package:eromi/features/library_admin/domain/library_sync_plan_port.dart';
import 'package:eromi/features/library_admin/presentation/providers/library_sync_providers.dart';
import 'package:eromi/features/library_admin/presentation/views/sync_plan/sync_plan_review_flow.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:eromi/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_list_order.dart';
import 'package:eromi/features/library_admin/presentation/views/home_library_dashboard/home_library_dashboard_rows.dart';
import 'package:eromi/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_management_section.dart';
import 'package:eromi/features/library_admin/domain/libraries_state.dart';
import 'package:eromi/features/library_admin/domain/library_sync_state.dart';
import 'package:eromi/features/library_admin/domain/library_sidebar_layout.dart';
import 'package:eromi/features/library_admin/domain/metadata_refresh_types.dart';
import 'package:eromi/features/library_admin/domain/sync_library_types.dart';
import 'package:eromi/features/library_admin/domain/local_library.dart';
import 'package:eromi/features/home/public/home_library_stat.dart';
import 'package:eromi/shared/application/product_ui_flags.dart';
import 'package:eromi/shared/ui/patterns/home/home_library_dashboard_models.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:eromi/features/library_admin/presentation/feedback/metadata_refresh_toasts.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:eromi/features/home/public/providers/home_library_stats_stream.dart';

/// 生产首页「我的漫画库」区块：库列表 UI + 扫描/编辑/排序等编排。
class HomeLibraryManagementPanel extends HookConsumerWidget {
  const HomeLibraryManagementPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<HomeLibraryStat> stats = ref
        .watch(homeLibraryStatsStreamProvider)
        .maybeWhen(
          data: (List<HomeLibraryStat> data) => data,
          orElse: () => const <HomeLibraryStat>[],
        );
    final LibrariesState? libraryState = ref
        .watch(librariesStateProvider)
        .asData
        ?.value;
    final List<LocalLibrary> libraries =
        libraryState?.libraries ?? const <LocalLibrary>[];
    final LibrarySyncState sync = ref.watch(librarySyncStateProvider);
    final String? refreshingLibraryId = ref.watch(
      libraryMetadataRefreshTargetLibraryIdStateProvider,
    );

    final ValueNotifier<List<LocalLibrary>?> pendingOrder =
        useState<List<LocalLibrary>?>(null);
    useEffect(() {
      pendingOrder.value = null;
      return null;
    }, <Object?>[libraries]);
    final List<LocalLibrary> ordered = pendingOrder.value ?? libraries;

    final DateTime now = DateTime.now();
    final List<HomeLibraryDashboardRow> rows = buildHomeLibraryDashboardRows(
      libraries: ordered,
      stats: stats,
      now: now,
      activity: sync.activity,
      metadataRefreshLibraryId: refreshingLibraryId,
      includeImageSet: kImageSetLibraryUiEnabled,
    );

    final Map<String, LocalLibrary> libraryById = <String, LocalLibrary>{
      for (final LocalLibrary library in libraries) library.libraryId: library,
    };

    void handleReorder(int oldIndex, int newIndex) {
      final List<LocalLibrary> reordered = kImageSetLibraryUiEnabled
          ? applyHomeLibraryListReorder(ordered, oldIndex, newIndex)
          : applyHomeLibraryListReorderKeepingImageSets(
              ordered,
              oldIndex,
              newIndex,
            );
      final List<LocalLibrary> next = _pinnedFirst(reordered);
      if (_sameLibraryIds(ordered, next)) {
        return;
      }
      pendingOrder.value = next;
      unawaited(_persistOrder(context, ref, next, pendingOrder));
    }

    void handleAction(String libraryId, HomeLibraryManagementAction action) {
      final LocalLibrary? library = libraryById[libraryId];
      if (library == null) {
        return;
      }
      unawaited(_runLibraryAction(context, ref, library, action));
    }

    final LibraryManagementCommands management = ref.read(
      libraryManagementCommandsProvider,
    );

    final statuses =
        ref.watch(librarySyncPlanStatusesProvider).asData?.value ??
        const <SyncPlanStatus>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final status in statuses)
          if (status.phase != SyncPlanPhase.cancelled &&
              libraryById.containsKey(status.key.libraryId))
            _PlanEntry(
              status: status,
              library: libraryById[status.key.libraryId]!,
              blocked: sync.running,
            ),
        HomeLibraryManagementSection(
          libraries: rows,
          onLibraryOpen: (String libraryId) =>
              unawaited(management.openLibrary(context, libraryId)),
          onLibraryAction: handleAction,
          onAddLocalLibrary: () =>
              unawaited(management.addLocalLibrary(context)),
          onAddImageSetLibrary: kImageSetLibraryUiEnabled
              ? () => unawaited(management.addImageSetLibrary(context))
              : null,
          onAddRemoteLibrary: () =>
              unawaited(management.addRemoteLibrary(context)),
          onLibrariesReorder: handleReorder,
        ),
      ],
    );
  }
}

class _PlanEntry extends ConsumerWidget {
  const _PlanEntry({
    required this.status,
    required this.library,
    required this.blocked,
  });
  final SyncPlanStatus status;
  final LocalLibrary library;
  final bool blocked;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final plan = status.key;
    final generating = status.phase == SyncPlanPhase.generating;
    final mode = plan.mode == ScanMode.full
        ? l10n.libraryDeepScan
        : l10n.libraryScan;
    final label = switch (status.phase) {
      SyncPlanPhase.generating => l10n.syncPlanReviewLoading,
      SyncPlanPhase.ready => l10n.syncPlanReady,
      SyncPlanPhase.failed =>
        '${syncPlanError(context, status.message!)} · ${l10n.commonRetry}',
      SyncPlanPhase.cancelled => '',
    };
    return ListTile(
      title: Text('${localLibraryDisplayName(library)} · $mode'),
      subtitle: Text(label),
      onTap: blocked || generating
          ? null
          : () => ref
                .read(libraryManagementCommandsProvider)
                .scanLibrary(context, plan.libraryId, mode: plan.mode),
      trailing: AppTooltip(
        message: generating ? l10n.syncPlanCancel : l10n.syncPlanDiscard,
        excludeFromSemantics: true,
        child: Semantics(
          label: generating ? l10n.syncPlanCancel : l10n.syncPlanDiscard,
          child: IconButton(
            icon: const Icon(Icons.close),
            onPressed: blocked
                ? null
                : () {
                    final port = ref.read(librarySyncPlanPortProvider);
                    if (generating) {
                      port.cancel(plan);
                    } else {
                      port.discard(plan);
                    }
                  },
          ),
        ),
      ),
    );
  }
}

List<LocalLibrary> _pinnedFirst(List<LocalLibrary> libraries) {
  final LibrarySidebarSections sections = splitLibrarySidebar(libraries);
  return <LocalLibrary>[...sections.pinned, ...sections.unpinned];
}

bool _sameLibraryIds(List<LocalLibrary> a, List<LocalLibrary> b) {
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i].libraryId != b[i].libraryId) {
      return false;
    }
  }
  return true;
}

Future<void> _persistOrder(
  BuildContext context,
  WidgetRef ref,
  List<LocalLibrary> next,
  ValueNotifier<List<LocalLibrary>?> pendingOrder,
) async {
  final LibrarySidebarSections sections = splitLibrarySidebar(next);
  try {
    await ref.read(updateLibrarySidebarCommandProvider)(
      encodeLibrarySidebarLayout(
        pinned: sections.pinned,
        unpinned: sections.unpinned,
      ),
    );
  } catch (err) {
    pendingOrder.value = null;
    if (context.mounted) {
      showErrorSnackbar(context, err);
    }
  }
}

Future<void> _runLibraryAction(
  BuildContext context,
  WidgetRef ref,
  LocalLibrary library,
  HomeLibraryManagementAction action,
) async {
  final LibraryManagementCommands management = ref.read(
    libraryManagementCommandsProvider,
  );
  final String libraryId = library.libraryId;
  switch (action) {
    case HomeLibraryManagementAction.scan:
      await management.scanLibrary(context, libraryId);
    case HomeLibraryManagementAction.deepScan:
      await management.scanLibrary(context, libraryId, mode: ScanMode.full);
    case HomeLibraryManagementAction.refreshMetadata:
      if (ref.read(libraryMetadataRefreshTargetLibraryIdStateProvider) ==
          libraryId) {
        ref.read(cancelMetadataRefreshCommandProvider)();
        return;
      }
      try {
        final MetadataRefreshBatchResult result = await ref.read(
          refreshLibraryMetadataCommandProvider,
        )(libraryId: libraryId, name: localLibraryDisplayName(library));
        if (context.mounted) {
          showMetadataRefreshBatchToast(context, result);
        }
      } catch (err) {
        if (context.mounted) {
          showErrorSnackbar(context, err);
        }
      }
    case HomeLibraryManagementAction.edit:
      await management.editLibrarySettings(context, library);
    case HomeLibraryManagementAction.delete:
      await management.deleteLibrary(context, library);
  }
}
