import 'package:flutter/material.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library_sync_menu.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class HomeLibraryRowMoreMenu extends StatelessWidget {
  const HomeLibraryRowMoreMenu({
    super.key,
    required this.l10n,
    required this.row,
    this.onAction,
  });

  final AppLocalizations l10n;
  final HomeLibraryDashboardRow row;
  final ValueChanged<HomeLibraryManagementAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final bool menuEnabled = onAction != null;
    M3EMenuNode scanEntry(
      String label,
      Widget leading,
      HomeLibraryManagementAction action,
    ) {
      if (row.syncLocked) {
        return disabledLibrarySyncEntry(
          label: label,
          leading: leading,
          reason: row.scanInProgress
              ? l10n.scanSyncing
              : l10n.librarySyncBlocked,
        );
      }
      final bool enabled = menuEnabled && !row.metadataRefreshInProgress;
      return M3EMenuEntry(
        label: label,
        leading: leading,
        enabled: enabled,
        onPressed: enabled ? () => onAction?.call(action) : null,
      );
    }

    void emit(HomeLibraryManagementAction action) {
      onAction?.call(action);
    }

    final bool comicCatalog = row.catalogKind == HomeLibraryCatalogKind.comic;
    final bool imageSetCatalog =
        row.catalogKind == HomeLibraryCatalogKind.imageSet;
    // Image set sync ignores ScanMode in core; expose a single scan entry only.
    final List<M3EMenuNode> entries = <M3EMenuNode>[
      if (comicCatalog || imageSetCatalog)
        scanEntry(
          l10n.sidebarScanLibrary,
          const Icon(LucideIcons.scanSearch),
          HomeLibraryManagementAction.scan,
        ),
      if (comicCatalog)
        scanEntry(
          l10n.sidebarDeepScanLibrary,
          const Icon(LucideIcons.radar),
          HomeLibraryManagementAction.deepScan,
        ),
      if (comicCatalog)
        M3EMenuEntry(
          label: l10n.refreshMetadata,
          leading: const Icon(LucideIcons.refreshCw),
          enabled: menuEnabled && !row.metadataRefreshInProgress,
          onPressed: menuEnabled && !row.metadataRefreshInProgress
              ? () => emit(HomeLibraryManagementAction.refreshMetadata)
              : null,
        ),
      M3EMenuEntry(
        label: row.kind == HomeLibraryKind.remote
            ? l10n.sidebarEditLibraryConnection
            : l10n.sidebarEditLibrary,
        leading: const Icon(LucideIcons.squarePen),
        enabled: menuEnabled,
        onPressed: menuEnabled
            ? () => emit(HomeLibraryManagementAction.edit)
            : null,
      ),
      M3EMenuEntry(
        label: l10n.sidebarDeleteLibrary,
        leading: Icon(LucideIcons.trash2, color: scheme.error),
        isDestructive: true,
        enabled: menuEnabled,
        onPressed: menuEnabled
            ? () => emit(HomeLibraryManagementAction.delete)
            : null,
      ),
    ];

    return AnchoredMenu(
      enabled: menuEnabled,
      position: M3EMenuAnchorPosition.bottomEnd,
      children: entries,
      anchorBuilder: (BuildContext context, VoidCallback open) {
        return M3EIconButton(
          icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
          variant: M3EIconButtonVariant.standard,
          size: M3EIconButtonSize.md,
          tooltip: l10n.metadataMoreActions,
          semanticLabel: l10n.metadataMoreActions,
          onPressed: menuEnabled ? open : null,
        );
      },
    );
  }
}
