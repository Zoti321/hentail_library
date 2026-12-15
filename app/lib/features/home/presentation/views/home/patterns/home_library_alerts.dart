import 'package:hentai_library/shared/ui/patterns/home/home_library_dashboard_models.dart';

import 'dart:async';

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

/// Leading status icon size (M3 baseline).
const double _kAlertLeadingIconSize = 24;

/// Soft card corner for an in-flow banner (M3 medium–large shape).
const double _kAlertCornerRadius = 16;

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
    final status = ref.watch(
      homeAlertSyncStatusProvider.select((lookup) => lookup(alert.libraryId)),
    );
    final scanButton = M3EButton(
      onPressed: status == HomeLibrarySyncStatus.idle
          ? () => unawaited(_syncLibrary(context, ref))
          : null,
      style: M3EButtonStyle.tonal,
      size: M3EButtonSize.sm,
      icon: const Icon(Symbols.document_scanner),
      label: Text(switch (status) {
        HomeLibrarySyncStatus.syncing => l10n.scanSyncing,
        HomeLibrarySyncStatus.queued => l10n.librarySyncQueued,
        _ => l10n.homeScanLibrary,
      }),
    );
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final M3ESpacing spacing = theme.spacing;
    final bool isError =
        alert.kind == HomeLibraryAlertKind.remoteUnreachable ||
        alert.kind == HomeLibraryAlertKind.syncFailed;
    final Color containerColor = isError
        ? scheme.errorContainer
        : scheme.tertiaryContainer;
    final Color onContainer = isError
        ? scheme.onErrorContainer
        : scheme.onTertiaryContainer;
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

    return Semantics(
      container: true,
      liveRegion: isError,
      child: Material(
        color: containerColor,
        borderRadius: BorderRadius.circular(_kAlertCornerRadius),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            spacing.lg,
            spacing.lg,
            spacing.lg,
            spacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(
                      icon,
                      color: onContainer,
                      size: _kAlertLeadingIconSize,
                    ),
                  ),
                  SizedBox(width: spacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          message,
                          style: theme.typeScale.bodyMedium.copyWith(
                            color: onContainer,
                            height: 1.4,
                          ),
                        ),
                        if (alert.lastErrorMessage case final String detail
                            when detail.isNotEmpty &&
                                alert.kind == HomeLibraryAlertKind.syncFailed)
                          Padding(
                            padding: EdgeInsets.only(top: spacing.xs),
                            child: Text(
                              detail,
                              style: theme.typeScale.labelSmall.copyWith(
                                color: onContainer.withValues(alpha: 0.8),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              // M3 spacing: clear gap between body and actions (space200≈16).
              SizedBox(height: spacing.lg),
              // Material Banner: dismissive left, confirming right; end-aligned.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    M3EButton(
                      onPressed: () => ref
                          .read(homeAlertDismissStoreProvider.notifier)
                          .dismiss(alert),
                      style: M3EButtonStyle.text,
                      size: M3EButtonSize.sm,
                      label: Text(l10n.homeAlertDismissLater),
                    ),
                    if (status == HomeLibrarySyncStatus.blocked)
                      Tooltip(
                        message: l10n.librarySyncBlocked,
                        triggerMode: TooltipTriggerMode.tap,
                        waitDuration: kIconTooltipWait,
                        child: scanButton,
                      )
                    else
                      scanButton,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _syncLibrary(BuildContext context, WidgetRef ref) async {
    final HomeScanLibraryCommand scan = ref.read(
      homeScanLibraryCommandProvider,
    );
    final HomeAlertDismissStore dismissStore = ref.read(
      homeAlertDismissStoreProvider.notifier,
    );
    await scan(context, alert.libraryId);
    if (!context.mounted) {
      return;
    }
    await dismissStore.clearDismissAfterAlertSync(alert.libraryId);
  }
}
