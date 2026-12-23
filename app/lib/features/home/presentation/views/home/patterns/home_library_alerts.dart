import 'package:hentai_library/features/home/domain/home_alert_dismissal.dart';
import 'package:hentai_library/features/home/presentation/views/home/patterns/home_retry_notice.dart';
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
    if (alertsAsync.hasError) {
      return HomeRetryNotice(
        message: context.l10n.homeAlertsUnavailable,
        onRetry: () => ref.invalidate(homeLibraryAlertsStreamProvider),
      );
    }
    if (alertsAsync.isLoading) return Text(context.l10n.homeAlertsLoading);
    final alerts = alertsAsync.requireValue;
    if (alerts.isEmpty) return const SizedBox.shrink();
    final dismissed = ref.watch(homeAlertDismissStoreProvider);
    if (dismissed.hasError) {
      return HomeRetryNotice(
        message: context.l10n.homeAlertsUnavailable,
        onRetry: () => ref.invalidate(homeAlertDismissStoreProvider),
      );
    }
    final entries = dismissed.value;
    if (entries == null) return Text(context.l10n.homeAlertsLoading);
    final hides = ref.watch(homeAlertHidesProvider);
    final gap = PageLayoutSpec.of(context).listItemGap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final alert in filterDismissedHomeAlerts(
          alerts: alerts,
          dismissed: entries,
        ))
          if (hides[alert.identity] != HideStatus.saving)
            Padding(
              key: ObjectKey(alert),
              padding: EdgeInsets.only(bottom: gap),
              child: _HomeLibraryAlertCard(
                alert: alert,
                failed: hides[alert.identity] == HideStatus.failed,
              ),
            ),
      ],
    );
  }
}

class _HomeLibraryAlertCard extends ConsumerStatefulWidget {
  const _HomeLibraryAlertCard({required this.alert, required this.failed});

  final HomeLibraryAlert alert;
  final bool failed;
  @override
  ConsumerState<_HomeLibraryAlertCard> createState() =>
      _HomeLibraryAlertCardState();
}

class _HomeLibraryAlertCardState extends ConsumerState<_HomeLibraryAlertCard> {
  bool expanded = false;
  HomeLibraryAlert get alert => widget.alert;

  void _hide() =>
      unawaited(ref.read(homeAlertHidesProvider.notifier).hide(alert));

  @override
  Widget build(BuildContext context) {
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
                        if (alert.kind == HomeLibraryAlertKind.syncFailed &&
                            alert.lastErrorMessage?.isNotEmpty == true) ...[
                          Semantics(
                            expanded: expanded,
                            child: M3EButton(
                              style: M3EButtonStyle.text,
                              size: M3EButtonSize.sm,
                              label: Text(
                                expanded
                                    ? l10n.homeAlertCollapse
                                    : l10n.homeAlertDetails,
                              ),
                              onPressed: () =>
                                  setState(() => expanded = !expanded),
                            ),
                          ),
                          if (expanded)
                            Text(
                              _safeDetails(l10n, alert.lastErrorMessage!),
                              style: theme.typeScale.bodySmall.copyWith(
                                color: onContainer,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              // M3 spacing: clear gap between body and actions (space200≈16).
              SizedBox(height: spacing.lg),
              if (widget.failed)
                HomeRetryNotice(
                  message: l10n.homeAlertHideFailed(alert.displayName),
                  onRetry: _hide,
                )
              else
                Text(
                  l10n.homeAlertHideHint,
                  textAlign: TextAlign.end,
                  style: theme.typeScale.bodySmall.copyWith(color: onContainer),
                ),
              // Material Banner: dismissive left, confirming right; end-aligned.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (!widget.failed)
                      M3EButton(
                        onPressed: _hide,
                        style: M3EButtonStyle.text,
                        size: M3EButtonSize.sm,
                        label: Text(l10n.homeAlertHide),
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

// Platform errors can include credentials, full paths or private endpoints.
// Only surface known categories, never the raw diagnostic text.
String _safeDetails(AppLocalizations l10n, String message) {
  final text = message.toLowerCase();
  if (text.contains('timeout') ||
      text.contains('timed out') ||
      text.contains('超时')) {
    return l10n.homeAlertTimeout;
  }
  if (text.contains('denied') ||
      text.contains('unauthorized') ||
      text.contains('权限')) {
    return l10n.homeAlertAccess;
  }
  return l10n.homeAlertUnknown;
}
