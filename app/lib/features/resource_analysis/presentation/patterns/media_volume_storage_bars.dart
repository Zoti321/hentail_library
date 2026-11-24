import 'package:flutter/material.dart';
import 'package:hentai_library/core/util/format_byte_size.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Segmented storage bars: catalog Resource total size vs volume capacity.
///
/// Does not claim exact disk allocation (ADR-0070 / hard links / sparse).
class MediaVolumeStorageBars extends StatelessWidget {
  const MediaVolumeStorageBars({
    super.key,
    required this.volumes,
    this.remoteResourceTotalSizeKnown = 0,
    this.resourceTotalSizeUnknownCount = 0,
  });

  final List<VolumeStorageBar> volumes;
  final int remoteResourceTotalSizeKnown;
  final int resourceTotalSizeUnknownCount;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final List<Color> palette = _segmentPalette(scheme);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.mediaStorageSection,
          style: theme.typeScale.titleMedium.copyWith(color: scheme.onSurface),
        ),
        SizedBox(height: theme.spacing.xs),
        Text(
          l10n.mediaStorageCaption,
          style: theme.typeScale.bodySmall.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (volumes.isEmpty && remoteResourceTotalSizeKnown <= 0) ...<Widget>[
          SizedBox(height: theme.spacing.md),
          Text(
            l10n.mediaStorageEmpty,
            style: theme.typeScale.bodyMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        for (final VolumeStorageBar volume in volumes) ...<Widget>[
          SizedBox(height: theme.spacing.md),
          _VolumeBarCard(
            volume: volume,
            palette: palette,
          ),
        ],
        if (remoteResourceTotalSizeKnown > 0) ...<Widget>[
          SizedBox(height: theme.spacing.md),
          Text(
            l10n.mediaRemoteResourceSize(
              remoteResourceTotalSizeKnown.toReadableSize(),
            ),
            style: theme.typeScale.bodyMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (resourceTotalSizeUnknownCount > 0) ...<Widget>[
          SizedBox(height: theme.spacing.xs),
          Text(
            l10n.mediaResourceSizeUnknown(resourceTotalSizeUnknownCount),
            style: theme.typeScale.bodySmall.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _VolumeBarCard extends StatelessWidget {
  const _VolumeBarCard({
    required this.volume,
    required this.palette,
  });

  final VolumeStorageBar volume;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final int total = volume.totalBytes <= 0 ? 1 : volume.totalBytes;
    // Catalog known sizes are not exclusive disk blocks; cap segments to capacity.
    var remaining = total;
    final List<_BarSegment> librarySegments = <_BarSegment>[];
    for (var i = 0; i < volume.libraries.length; i++) {
      final LibraryStorageSegment library = volume.libraries[i];
      final int bytes = library.resourceTotalSizeKnown.clamp(0, remaining);
      if (bytes <= 0) {
        continue;
      }
      remaining -= bytes;
      librarySegments.add(
        _BarSegment(
          bytes: bytes,
          color: palette[i % palette.length],
          tooltip: l10n.mediaStorageLibraryTooltip(
            library.displayName,
            library.resourceTotalSizeKnown.toReadableSize(),
            _percent(library.resourceTotalSizeKnown, total),
          ),
        ),
      );
    }
    final int usedOther = (total - volume.availableBytes - volume.librariesBytes)
        .clamp(0, remaining);
    remaining -= usedOther;
    final int free = remaining;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                volume.volumeKey,
                style: theme.typeScale.titleSmall.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              l10n.mediaStorageVolumeSummary(
                volume.librariesBytes.toReadableSize(),
                volume.totalBytes.toReadableSize(),
              ),
              style: theme.typeScale.bodySmall.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SizedBox(height: theme.spacing.sm),
        _SegmentedBar(
          totalBytes: total,
          segments: <_BarSegment>[
            ...librarySegments,
            if (usedOther > 0)
              _BarSegment(
                bytes: usedOther,
                color: scheme.outlineVariant,
                tooltip: l10n.mediaStorageOtherTooltip(
                  usedOther.toReadableSize(),
                  _percent(usedOther, total),
                ),
              ),
            if (free > 0)
              _BarSegment(
                bytes: free,
                color: scheme.surfaceContainerHigh,
                tooltip: l10n.mediaStorageFreeTooltip(
                  free.toReadableSize(),
                  _percent(free, total),
                ),
              ),
          ],
        ),
        SizedBox(height: theme.spacing.sm),
        Wrap(
          spacing: theme.spacing.md,
          runSpacing: theme.spacing.xs,
          children: <Widget>[
            for (var i = 0; i < volume.libraries.length; i++)
              _LegendChip(
                color: palette[i % palette.length],
                label: volume.libraries[i].displayName,
              ),
          ],
        ),
      ],
    );
  }
}

class _BarSegment {
  const _BarSegment({
    required this.bytes,
    required this.color,
    required this.tooltip,
  });

  final int bytes;
  final Color color;
  final String tooltip;
}

class _SegmentedBar extends StatelessWidget {
  const _SegmentedBar({
    required this.totalBytes,
    required this.segments,
  });

  static const double _height = 16;
  /// Flex units mapped from byte ratios (avoids billion-scale [Expanded.flex]).
  static const int _flexScale = 10000;

  final int totalBytes;
  final List<_BarSegment> segments;

  @override
  Widget build(BuildContext context) {
    final List<_BarSegment> visible = segments
        .where((_BarSegment segment) => segment.bytes > 0)
        .toList(growable: false);
    if (visible.isEmpty || totalBytes <= 0) {
      return const SizedBox(height: _height);
    }

    final List<int> flexes = <int>[
      for (final _BarSegment segment in visible)
        ((segment.bytes / totalBytes) * _flexScale).round().clamp(1, _flexScale),
    ];

    final Color outline = M3ETheme.of(context).colorScheme.outlineVariant;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: outline),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          height: _height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < visible.length; i++)
                Expanded(
                  flex: flexes[i],
                  child: Tooltip(
                    message: visible[i].tooltip,
                    waitDuration: const Duration(milliseconds: 250),
                    child: ColoredBox(color: visible[i].color),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        SizedBox(width: theme.spacing.xs),
        Text(
          label,
          style: theme.typeScale.labelMedium.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

List<Color> _segmentPalette(M3EColorScheme scheme) {
  return <Color>[
    scheme.primary,
    scheme.secondary,
    scheme.tertiary,
    scheme.emphasis,
    scheme.primaryContainer,
    scheme.secondaryContainer,
  ];
}

String _percent(int part, int total) {
  if (total <= 0) {
    return '0';
  }
  final double value = (part * 100) / total;
  if (value > 0 && value < 0.1) {
    return '<0.1';
  }
  return value >= 10 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
}
