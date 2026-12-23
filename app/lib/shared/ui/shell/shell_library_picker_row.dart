import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class ShellLibraryPickerRow extends StatelessWidget {
  const ShellLibraryPickerRow({
    super.key,
    required this.row,
    required this.selected,
    required this.onTap,
  });

  final HomeLibraryDashboardRow row;
  final bool selected;
  final VoidCallback onTap;

  static const BorderRadius _capsuleRadius = BorderRadius.all(
    Radius.circular(28),
  );

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final String? status = switch (row.syncStatus) {
      HomeLibrarySyncStatus.syncing => context.l10n.scanSyncing,
      HomeLibrarySyncStatus.queued => context.l10n.librarySyncQueued,
      _ =>
        row.metadataRefreshInProgress
            ? context.l10n.homeLibraryMetadataRefreshInProgressHint
            : null,
    };
    final IconData icon = row.catalogKind == HomeLibraryCatalogKind.imageSet
        ? Icons.photo_library_outlined
        : row.kind == HomeLibraryKind.local
        ? Icons.folder_outlined
        : Icons.cloud_outlined;
    final Color foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;
    final Color labelColor = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;

    return Padding(
      padding: EdgeInsets.only(bottom: theme.spacing.xs),
      child: MouseRegion(
        cursor: ShellNavigationCursor.interactive,
        child: M3ETappable(
          onTap: onTap,
          semanticLabel: status == null
              ? row.displayName
              : '${row.displayName}, $status',
          builder: (BuildContext context, M3EInteractionState state) {
            final double alpha = state.opacity;
            return DecoratedBox(
              decoration: BoxDecoration(
                color: selected
                    ? scheme.secondaryContainer
                    : Colors.transparent,
                borderRadius: _capsuleRadius,
              ),
              child: ClipRRect(
                borderRadius: _capsuleRadius,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: theme.spacing.lg,
                        vertical: theme.spacing.md,
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(icon, size: 20, color: foreground),
                          SizedBox(width: theme.spacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  row.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.typeScale.labelLarge.copyWith(
                                    color: labelColor,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                                if (status != null)
                                  Text(
                                    status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.typeScale.labelSmall.copyWith(
                                      color: foreground,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (alpha > 0)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ColoredBox(
                            color: foreground.withValues(alpha: alpha),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
