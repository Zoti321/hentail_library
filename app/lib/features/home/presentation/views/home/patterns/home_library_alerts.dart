import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/presentation/providers/home_scan_library_command_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_alert_dismiss_notifier.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

class HomeLibraryAlertStack extends ConsumerWidget {
  const HomeLibraryAlertStack({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<HomeLibraryAlert>> alertsAsync = ref.watch(
      homeLibraryAlertsStreamProvider,
    );
    return alertsAsync.when(
      data: (List<HomeLibraryAlert> alerts) {
        if (alerts.isEmpty) {
          return const SizedBox.shrink();
        }
        final double gap = PageLayoutSpec.of(context).listItemGap;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: alerts
              .map(
                (HomeLibraryAlert alert) => Padding(
                  padding: EdgeInsets.only(bottom: gap),
                  child: _HomeLibraryAlertCard(alert: alert),
                ),
              )
              .toList(growable: false),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _HomeLibraryAlertCard extends ConsumerWidget {
  const _HomeLibraryAlertCard({required this.alert});

  final HomeLibraryAlert alert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final bool isError =
        alert.kind == HomeLibraryAlertKind.remoteUnreachable ||
        alert.kind == HomeLibraryAlertKind.syncFailed;
    final Color accent = isError ? scheme.error : scheme.tertiary;
    final IconData icon = switch (alert.kind) {
      HomeLibraryAlertKind.remoteUnreachable => Symbols.cloud_off,
      HomeLibraryAlertKind.syncFailed => Symbols.error,
      HomeLibraryAlertKind.staleSync => Symbols.schedule,
      HomeLibraryAlertKind.pendingResourcesDetected => Symbols.file_upload,
    };
    final String message = switch (alert.kind) {
      HomeLibraryAlertKind.remoteUnreachable => l10n.homeAlertRemoteUnreachable(
        alert.displayName,
      ),
      HomeLibraryAlertKind.syncFailed => l10n.homeAlertSyncFailed(
        alert.displayName,
      ),
      HomeLibraryAlertKind.staleSync => l10n.homeAlertStaleSync(
        alert.displayName,
        alert.staleDays ?? 1,
      ),
      HomeLibraryAlertKind.pendingResourcesDetected =>
        l10n.homeAlertPendingResources(
          alert.displayName,
          alert.pendingResourceCount ?? 0,
          alert.pendingAddedCount ?? 0,
          alert.pendingChangedCount ?? 0,
        ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(accent.withAlpha(18), scheme.surface),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(120)),
      ),
      child: Padding(
        padding: EdgeInsets.all(theme.spacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: accent, size: 20),
            SizedBox(width: theme.spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    message,
                    style: theme.typeScale.bodyMedium.copyWith(
                      color: scheme.onSurface,
                      height: 1.4,
                    ),
                  ),
                  if (alert.lastErrorMessage case final String detail
                      when detail.isNotEmpty &&
                          alert.kind == HomeLibraryAlertKind.syncFailed)
                    Padding(
                      padding: EdgeInsets.only(top: theme.spacing.xs),
                      child: Text(
                        detail,
                        style: theme.typeScale.labelSmall.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  SizedBox(height: theme.spacing.sm),
                  Wrap(
                    spacing: theme.spacing.sm,
                    runSpacing: theme.spacing.xs,
                    children: <Widget>[
                      FilledButton.icon(
                        onPressed: () => _syncLibrary(context, ref),
                        icon: const Icon(Symbols.document_scanner, size: 16),
                        label: Text(l10n.homeScanLibrary),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => ref
                            .read(homeAlertDismissStoreProvider.notifier)
                            .dismiss(alert),
                        child: Text(l10n.homeAlertDismissLater),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _syncLibrary(BuildContext context, WidgetRef ref) async {
    await ref.read(homeScanLibraryCommandProvider)(
      context,
      alert.libraryId,
    );
    if (!context.mounted) {
      return;
    }
    await ref
        .read(homeAlertDismissStoreProvider.notifier)
        .clearDismissAfterAlertSync(alert.libraryId);
  }
}