import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_presentation.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/sync_library_types.dart';
import 'package:hentai_library/features/library_admin/presentation/providers/library_admin_state_providers.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/scan_library_controller.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_scan_progress_presentation.dart';
import 'package:hentai_library/features/library_admin/public/ui/l10n/library_admin_l10n.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Shell title-bar strip for coarse [SyncLibraryPhase] progress during Library sync.
///
/// Shown for silent and interactive runs; completion toasts stay in
/// [LibraryScanShellFeedback].
class LibraryScanShellProgress extends ConsumerWidget {
  const LibraryScanShellProgress({super.key});

  static const int _stageCount = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ScanLibraryState scan = ref.watch(scanLibraryControllerProvider);
    if (!scan.running) {
      return const SizedBox.shrink();
    }

    final AppLocalizations l10n = context.l10n;
    final SyncLibraryProgress? progress = scan.progress;
    final String? activeId = LibrarySyncActivity.fromRun(
      running: scan.running,
      targetLibraryId: scan.targetLibraryId,
      progress: progress,
    ).activeLibraryId;
    final LocalLibrary? activeLibrary = activeId == null
        ? null
        : ref.watch(librariesStateProvider).asData?.value.findById(activeId);
    final String? libraryName = activeLibrary == null
        ? null
        : localLibraryDisplayName(activeLibrary);
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final TextStyle labelStyle = theme.typeScale.labelMedium.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w500,
    );
    final TextStyle countStyle = theme.typeScale.labelSmall.copyWith(
      color: scheme.onSurfaceVariant,
    );

    final String phaseLabel = progress != null
        ? l10n.scanDialogRunningPhaseLabel(progress)
        : l10n.scanSyncing;
    final String? countLine = progress == null
        ? null
        : libraryScanProgressCountLine(l10n, progress);
    final int? stageIndex = progress == null
        ? null
        : libraryScanWithRootsStageIndex(progress);

    final Widget? name = libraryName == null
        ? null
        : Tooltip(
            message: libraryName,
            child: Text(
              libraryName,
              style: labelStyle.copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
    final Widget details = Row(
      children: [
        Expanded(
          child: Text(
            phaseLabel,
            style: labelStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (countLine != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              countLine,
              style: countStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ],
    );
    return Material(
      color: scheme.primary.withValues(alpha: 0.08),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool compact = constraints.maxWidth < 480;
            return Row(
              children: <Widget>[
                SizedBox(
                  width: 14,
                  height: 14,
                  child: M3EProgressIndicator.circular(
                    size: 14,
                    strokeWidth: 2,
                    color: scheme.primary,
                    showTrack: false,
                  ),
                ),
                const SizedBox(width: 8),
                if (!compact && stageIndex != null) ...<Widget>[
                  _StageDots(
                    stageCount: _stageCount,
                    currentIndex: stageIndex,
                    activeColor: scheme.primary,
                    inactiveColor: scheme.outlineVariant,
                  ),
                  const SizedBox(width: 8),
                ],
                if (compact && name != null)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [name, details],
                      ),
                    ),
                  )
                else ...[
                  if (name != null) ...[
                    Flexible(child: name),
                    const SizedBox(width: 8),
                  ],
                  Expanded(flex: 2, child: details),
                ],
                M3EButton(
                  onPressed: () => ref.read(cancelLibraryScanCommandProvider)(),
                  style: M3EButtonStyle.text,
                  size: M3EButtonSize.sm,
                  label: Text(
                    scan.targetLibraryId == null
                        ? l10n.libraryCancelSyncRun
                        : l10n.libraryCancelScan,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StageDots extends StatelessWidget {
  const _StageDots({
    required this.stageCount,
    required this.currentIndex,
    required this.activeColor,
    required this.inactiveColor,
  });

  final int stageCount;
  final int currentIndex;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int index = 0; index < stageCount; index++)
          _StageDot(
            index: index,
            stageCount: stageCount,
            currentIndex: currentIndex,
            activeColor: activeColor,
            inactiveColor: inactiveColor,
          ),
      ],
    );
  }
}

class _StageDot extends StatelessWidget {
  const _StageDot({
    required this.index,
    required this.stageCount,
    required this.currentIndex,
    required this.activeColor,
    required this.inactiveColor,
  });

  final int index;
  final int stageCount;
  final int currentIndex;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    final bool current = index == currentIndex;
    final bool past = index < currentIndex;
    return Container(
      margin: EdgeInsets.only(right: index == stageCount - 1 ? 0 : 3),
      width: current ? 10 : 6,
      height: 4,
      decoration: BoxDecoration(
        color: current || past ? activeColor : inactiveColor,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
