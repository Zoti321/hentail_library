import 'package:flutter/material.dart';
import 'package:hentai_library/core/util/format_byte_size.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_trash/domain/comic_purge_strategy.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

String _ellipsisMiddlePath(String path, {int maxLength = 56}) {
  if (path.length <= maxLength) {
    return path;
  }
  final int keep = (maxLength - 1) ~/ 2;
  return '${path.substring(0, keep)}…${path.substring(path.length - keep)}';
}

/// 永久删除（Comic purge）前的危险确认框：MD3E 壳 + 勾选闸门（ADR-0023）。
///
/// 单本传入 [title]；批量或「全部永久删除」传 null。混选时分别展示 Local / Remote 数量。
/// [impact] 列出受影响路径样本、计数与 Local Resource total size。
Future<bool> showTrashPurgeConfirmDialog({
  required BuildContext context,
  String? title,
  required PurgeImpactPreview impact,
}) async {
  final bool? confirmed = await LabDialogPresenter.showBasic<bool>(
    context,
    dialog: TrashPurgeConfirmDialog(title: title, impact: impact),
  );
  return confirmed ?? false;
}

class TrashPurgeConfirmDialog extends StatefulWidget {
  const TrashPurgeConfirmDialog({
    super.key,
    this.title,
    required this.impact,
  });

  final String? title;
  final PurgeImpactPreview impact;

  PurgeTargetCounts get counts => impact.counts;

  @override
  State<TrashPurgeConfirmDialog> createState() =>
      _TrashPurgeConfirmDialogState();
}

class _TrashPurgeConfirmDialogState extends State<TrashPurgeConfirmDialog> {
  bool _acknowledged = false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final PurgeTargetCounts counts = widget.impact.counts;
    final bool needsAcknowledgement = purgeRequiresAcknowledgement(counts);
    final bool canConfirm = !needsAcknowledgement || _acknowledged;

    final double maxHeight = MediaQuery.sizeOf(context).height * 0.7;
    final M3ESpacing spacing = theme.spacing;

    return M3EDialog(
      title: l10n.comicPurgeTitle,
      content: SizedBox(
        width: double.infinity,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _message(l10n),
                  style: theme.typeScale.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: spacing.md),
                _PurgeImpactSection(impact: widget.impact),
                if (needsAcknowledgement) ...<Widget>[
                  SizedBox(height: spacing.sm),
                  InkWell(
                    borderRadius: const BorderRadius.all(Radius.circular(12)),
                    onTap: () => setState(() => _acknowledged = !_acknowledged),
                    overlayColor: m3eStateLayerOverlay(scheme.onSurface),
                    child: Row(
                      children: <Widget>[
                        M3ECheckbox(
                          value: _acknowledged,
                          onChanged: (bool? value) =>
                              setState(() => _acknowledged = value ?? false),
                          focusable: true,
                        ),
                        SizedBox(width: spacing.sm),
                        Expanded(
                          child: Text(
                            counts.local > 0
                                ? l10n.comicDetailDeleteLocalAcknowledge
                                : l10n.comicPurgeRemoteAcknowledge,
                            style: theme.typeScale.bodyMedium.copyWith(
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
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
          onCancel: () => Navigator.of(context).pop(false),
          onConfirm: () => Navigator.of(context).pop(true),
          cancelLabel: l10n.commonCancel,
          confirmLabel: l10n.trashPurge,
          destructive: true,
          confirmEnabled: canConfirm,
        ),
      ],
    );
  }

  String _message(AppLocalizations l10n) {
    final String singleTitle = widget.title ?? '';
    final PurgeTargetCounts counts = widget.impact.counts;
    return switch (purgeConfirmCopyFor(counts)) {
      PurgeConfirmCopy.singleLocal => l10n.comicDetailDeleteLocalConfirm(
        singleTitle,
      ),
      PurgeConfirmCopy.singleRemote => l10n.comicDetailDeleteRemoteConfirm(
        singleTitle,
      ),
      PurgeConfirmCopy.batchLocal => l10n.comicPurgeLocalBatchConfirm(
        counts.local,
      ),
      PurgeConfirmCopy.batchRemote => l10n.comicPurgeRemoteBatchConfirm(
        counts.remote,
      ),
      PurgeConfirmCopy.mixed => l10n.comicPurgeMixedConfirm(
        counts.local,
        counts.remote,
      ),
    };
  }
}

class _PurgeImpactSection extends StatelessWidget {
  const _PurgeImpactSection({required this.impact});

  final PurgeImpactPreview impact;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final TextStyle headingStyle = theme.typeScale.titleSmall.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w600,
    );
    final TextStyle labelStyle = theme.typeScale.bodyMedium.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w600,
    );
    final TextStyle valueStyle = theme.typeScale.bodyMedium.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final TextStyle pathStyle = theme.typeScale.bodySmall.copyWith(
      color: scheme.onSurfaceVariant,
    );

    final PurgeTargetCounts counts = impact.counts;
    final int hiddenPaths = impact.affectedTotal - impact.samplePaths.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(l10n.comicPurgeImpactSection, style: headingStyle),
        const SizedBox(height: 8),
        if (counts.local > 0)
          _ImpactLine(
            label: l10n.comicPurgeImpactLocalCount,
            value: '${counts.local}',
            labelStyle: labelStyle,
            valueStyle: valueStyle,
          ),
        if (counts.remote > 0)
          _ImpactLine(
            label: l10n.comicPurgeImpactRemoteCount,
            value: '${counts.remote}',
            labelStyle: labelStyle,
            valueStyle: valueStyle,
          ),
        if (impact.hasLocalDiskImpact)
          _ImpactLine(
            label: l10n.comicPurgeImpactDiskSize,
            value: _diskSizeValue(l10n),
            labelStyle: labelStyle,
            valueStyle: valueStyle,
          ),
        if (impact.samplePaths.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(l10n.comicPurgeImpactPaths, style: labelStyle),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final String path in impact.samplePaths)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: SelectableText(
                        _ellipsisMiddlePath(path),
                        style: pathStyle,
                        maxLines: 2,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (impact.pathsTruncated && hiddenPaths > 0)
            Text(
              l10n.comicPurgeImpactPathsMore(hiddenPaths),
              style: valueStyle,
            ),
        ],
      ],
    );
  }

  String _diskSizeValue(AppLocalizations l10n) {
    final String size = formatByteSizeBin1024(impact.localBytesKnown);
    if (impact.sizeFromPartialLoad) {
      if (impact.localUnknownSizeCount > 0) {
        return l10n.comicPurgeImpactDiskSizePartialWithUnknown(
          size,
          impact.localUnknownSizeCount,
        );
      }
      return l10n.comicPurgeImpactDiskSizePartial(size);
    }
    if (impact.localUnknownSizeCount > 0) {
      return l10n.comicPurgeImpactDiskSizeWithUnknown(
        size,
        impact.localUnknownSizeCount,
      );
    }
    return size;
  }
}

class _ImpactLine extends StatelessWidget {
  const _ImpactLine({
    required this.label,
    required this.value,
    required this.labelStyle,
    required this.valueStyle,
  });

  final String label;
  final String value;
  final TextStyle labelStyle;
  final TextStyle valueStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          children: <TextSpan>[
            TextSpan(text: '$label: ', style: labelStyle),
            TextSpan(text: value, style: valueStyle),
          ],
        ),
      ),
    );
  }
}
