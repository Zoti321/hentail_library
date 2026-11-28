import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_candidate_plan.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

typedef SyncPlanPairDecision = Future<void> Function({
  required String fromComicId,
  required String toComicId,
});

/// Returns `true` when the user confirms sync after reviewing the plan.
Future<bool> showSyncPlanReviewDialog({
  required BuildContext context,
  required LibrarySyncCandidatePlan plan,
  required SyncPlanPairDecision onConfirmPair,
  required SyncPlanPairDecision onRejectPair,
}) async {
  final bool? confirmed = await LabDialogPresenter.showBasic<bool>(
    context,
    barrierDismissible: false,
    dialog: SyncPlanReviewDialog(
      initialPlan: plan,
      onConfirmPair: onConfirmPair,
      onRejectPair: onRejectPair,
    ),
  );
  return confirmed ?? false;
}

class SyncPlanReviewDialog extends StatefulWidget {
  const SyncPlanReviewDialog({
    super.key,
    required this.initialPlan,
    required this.onConfirmPair,
    required this.onRejectPair,
  });

  final LibrarySyncCandidatePlan initialPlan;
  final SyncPlanPairDecision onConfirmPair;
  final SyncPlanPairDecision onRejectPair;

  @override
  State<SyncPlanReviewDialog> createState() => _SyncPlanReviewDialogState();
}

class _SyncPlanReviewDialogState extends State<SyncPlanReviewDialog> {
  late LibrarySyncCandidatePlan _plan;
  bool _busy = false;
  String? _busyPairKey;
  String? _error;

  @override
  void initState() {
    super.initState();
    _plan = widget.initialPlan;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final bool canSync = !_busy && !_plan.hasPendingAmbiguous;

    final double textScale = MediaQuery.textScalerOf(context).scale(1);
    final double maxHeight =
        MediaQuery.sizeOf(context).height * (0.7 * textScale).clamp(0.7, 0.85);

    return M3EDialog(
      title: l10n.syncPlanReviewTitle,
      content: SizedBox(
        width: double.infinity,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(l10n.syncPlanReviewIntro),
                const SizedBox(height: 16),
                _SummaryLine(
                  label: l10n.syncPlanReviewAdds,
                  value: _plan.adds.length.toString(),
                ),
                _SummaryLine(
                  label: l10n.syncPlanReviewRemoves,
                  value: _plan.removes.length.toString(),
                ),
                _SummaryLine(
                  label: l10n.syncPlanReviewEligibleMigrations,
                  value: _plan.eligibleMigrations.length.toString(),
                ),
                _SummaryLine(
                  label: l10n.syncPlanReviewConfirmedMigrations,
                  value: _plan.confirmedMigrations.length.toString(),
                ),
                _SummaryLine(
                  label: l10n.syncPlanReviewPendingAmbiguous,
                  value: _plan.pendingAmbiguousPairCount.toString(),
                ),
                if (_plan.hasPendingAmbiguous) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    l10n.syncPlanReviewAmbiguousGateHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: M3ETheme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                if (_plan.ambiguousMigrations.any(
                  (SyncPlanAmbiguousBucket b) => b.pairs.isNotEmpty,
                )) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(
                    l10n.syncPlanReviewAmbiguousSection,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  for (final SyncPlanAmbiguousBucket bucket
                      in _plan.ambiguousMigrations)
                    for (final SyncPlanAmbiguousPair pair in bucket.pairs)
                      _AmbiguousPairCard(
                        pair: pair,
                        digest: bucket.digest,
                        busy: _busyPairKey == _pairKey(pair),
                        enabled: !_busy,
                        onConfirm: () => _decide(pair: pair, confirm: true),
                        onReject: () => _decide(pair: pair, confirm: false),
                      ),
                ],
                if (_hasDetailLists) ...<Widget>[
                  const SizedBox(height: 8),
                  ExpansionTile(
                    // Progressive disclosure: path lists behind the tile.
                    initiallyExpanded: false,
                    title: Text(l10n.syncPlanReviewDetailsTitle),
                    children: <Widget>[
                      for (final SyncPlanMigration migration
                          in _plan.eligibleMigrations)
                        _PathDetailTile(
                          title: l10n.syncPlanReviewEligibleMigrations,
                          fromPath: migration.fromPath,
                          toPath: migration.toPath,
                        ),
                      for (final SyncPlanMigration migration
                          in _plan.confirmedMigrations)
                        _PathDetailTile(
                          title: l10n.syncPlanReviewConfirmedMigrations,
                          fromPath: migration.fromPath,
                          toPath: migration.toPath,
                        ),
                      for (final SyncPlanComicRef ref in _plan.adds)
                        ListTile(
                          dense: true,
                          title: Text(l10n.syncPlanReviewAdds),
                          subtitle: Text(
                            ref.path,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      for (final SyncPlanComicRef ref in _plan.removes)
                        ListTile(
                          dense: true,
                          title: Text(l10n.syncPlanReviewRemoves),
                          subtitle: Text(
                            ref.path,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomDivider: true,
      actions: <Widget>[
        DialogActionBar(
          onCancel: () {
            if (!_busy) {
              Navigator.of(context).pop(false);
            }
          },
          onConfirm: () {
            if (canSync) {
              Navigator.of(context).pop(true);
            }
          },
          cancelLabel: l10n.commonCancel,
          confirmEnabled: canSync,
          saving: _busy,
          confirmLabel: canSync
              ? l10n.syncPlanReviewConfirmSync
              : l10n.syncPlanReviewConfirmSyncDisabled,
        ),
      ],
    );
  }

  bool get _hasDetailLists =>
      _plan.adds.isNotEmpty ||
      _plan.removes.isNotEmpty ||
      _plan.eligibleMigrations.isNotEmpty ||
      _plan.confirmedMigrations.isNotEmpty;

  String _pairKey(SyncPlanAmbiguousPair pair) =>
      '${pair.fromComicId}>${pair.toComicId}';

  Future<void> _decide({
    required SyncPlanAmbiguousPair pair,
    required bool confirm,
  }) async {
    if (_busy || pair.status != PathMigrationPairStatus.pending) {
      return;
    }
    final AppLocalizations l10n = context.l10n;
    if (!confirm) {
      final bool rejected = await showConfirmDialog(
        context,
        title: l10n.syncPlanReviewRejectTitle,
        content: Text(l10n.syncPlanReviewRejectBody),
        confirmLabel: l10n.syncPlanReviewRejectConfirm,
        destructive: true,
      );
      if (!rejected || !mounted) {
        return;
      }
    }

    setState(() {
      _busy = true;
      _busyPairKey = _pairKey(pair);
      _error = null;
    });
    try {
      if (confirm) {
        await widget.onConfirmPair(
          fromComicId: pair.fromComicId,
          toComicId: pair.toComicId,
        );
      } else {
        await widget.onRejectPair(
          fromComicId: pair.fromComicId,
          toComicId: pair.toComicId,
        );
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _plan = _plan.withPairStatus(
          fromComicId: pair.fromComicId,
          toComicId: pair.toComicId,
          status: confirm
              ? PathMigrationPairStatus.confirmed
              : PathMigrationPairStatus.rejected,
        );
        _busy = false;
        _busyPairKey = null;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _busyPairKey = null;
        _error = error.toString();
      });
    }
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style,
          children: <TextSpan>[
            TextSpan(
              text: '$label: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}

class _AmbiguousPairCard extends StatelessWidget {
  const _AmbiguousPairCard({
    required this.pair,
    required this.digest,
    required this.busy,
    required this.enabled,
    required this.onConfirm,
    required this.onReject,
  });

  final SyncPlanAmbiguousPair pair;
  final String digest;
  final bool busy;
  final bool enabled;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final bool pending = pair.status == PathMigrationPairStatus.pending;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.syncPlanReviewAmbiguousDigest(
                        digest.length > 12 ? digest.substring(0, 12) : digest,
                      ),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _statusLabel(l10n, pair.status),
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              PathCompareBlock(
                fromPath: pair.fromPath,
                toPath: pair.toPath,
                fromLabel: l10n.syncPlanReviewFromPath,
                toLabel: l10n.syncPlanReviewToPath,
              ),
              if (pending) ...<Widget>[
                const SizedBox(height: 12),
                if (busy)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: M3EProgressIndicator.circular(
                        size: 20,
                        strokeWidth: 2,
                        showTrack: false,
                      ),
                    ),
                  )
                else
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      M3EButton(
                        onPressed: enabled ? onReject : null,
                        style: M3EButtonStyle.text,
                        size: M3EButtonSize.sm,
                        label: Text(l10n.syncPlanReviewRejectAction),
                      ),
                      M3EButton(
                        onPressed: enabled ? onConfirm : null,
                        style: M3EButtonStyle.filled,
                        size: M3EButtonSize.sm,
                        label: Text(l10n.syncPlanReviewConfirmAction),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _statusLabel(AppLocalizations l10n, PathMigrationPairStatus status) {
    return switch (status) {
      PathMigrationPairStatus.pending => l10n.syncPlanReviewStatusPending,
      PathMigrationPairStatus.confirmed => l10n.syncPlanReviewStatusConfirmed,
      PathMigrationPairStatus.rejected => l10n.syncPlanReviewStatusRejected,
    };
  }
}

class _PathDetailTile extends StatelessWidget {
  const _PathDetailTile({
    required this.title,
    required this.fromPath,
    required this.toPath,
  });

  final String title;
  final String fromPath;
  final String toPath;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      title: Text(title),
      subtitle: PathCompareBlock(fromPath: fromPath, toPath: toPath),
    );
  }
}
