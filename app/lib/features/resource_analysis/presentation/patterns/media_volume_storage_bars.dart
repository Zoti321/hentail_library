import 'package:flutter/material.dart';
import 'package:hentai_library/core/util/format_byte_size.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// System volume usage and cached resource sizes have independent measurements.
class MediaVolumeStorageBars extends StatelessWidget {
  const MediaVolumeStorageBars({
    super.key,
    required this.volumes,
    required this.resourceTotalSizeKnown,
    this.remoteLibraries = const [],
    this.unavailableLibraries = const [],
    this.resourceTotalSizeUnknownCount = 0,
    this.onRetry,
  });

  final List<VolumeStorageBar> volumes;
  final int resourceTotalSizeKnown;
  final List<LibraryStorageSummary> remoteLibraries;
  final List<LibraryStorageSummary> unavailableLibraries;
  final int resourceTotalSizeUnknownCount;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final hasCapacityError =
        unavailableLibraries.isNotEmpty ||
        volumes.any((volume) => !volume.hasValidCapacity);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.mediaStorageSection,
            style: theme.typeScale.titleMedium.copyWith(
              color: scheme.onSurface,
            ),
          ),
        ),
        SizedBox(height: theme.spacing.md),
        Text(
          l10n.mediaResourceTotalSize,
          style: theme.typeScale.bodyMedium.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: theme.spacing.xs),
        Text(
          resourceTotalSizeKnown.toReadableSize(),
          style: theme.typeScale.headlineSmall.copyWith(
            color: scheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (resourceTotalSizeUnknownCount > 0) ...[
          SizedBox(height: theme.spacing.xs),
          Text(
            l10n.mediaResourceSizeUnknown(resourceTotalSizeUnknownCount),
            style: theme.typeScale.bodyMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        SizedBox(height: theme.spacing.sm),
        Text(
          l10n.mediaStorageCaption,
          style: theme.typeScale.bodySmall.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (volumes.isEmpty &&
            unavailableLibraries.isEmpty &&
            remoteLibraries.isEmpty) ...[
          SizedBox(height: theme.spacing.lg),
          Text(
            l10n.mediaStorageEmpty,
            style: theme.typeScale.bodyMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        for (final volume in volumes) ...[
          SizedBox(height: theme.spacing.lg),
          Divider(height: 1, color: scheme.outlineVariant),
          SizedBox(height: theme.spacing.lg),
          _VolumeStorageDetails(volume: volume),
        ],
        if (unavailableLibraries.isNotEmpty) ...[
          SizedBox(height: theme.spacing.lg),
          Divider(height: 1, color: scheme.outlineVariant),
          SizedBox(height: theme.spacing.lg),
          Semantics(
            header: true,
            child: Text(
              l10n.mediaStorageUnavailable,
              style: theme.typeScale.titleSmall.copyWith(
                color: scheme.onSurface,
              ),
            ),
          ),
          SizedBox(height: theme.spacing.xs),
          Text(
            l10n.mediaStorageUnavailableCaption,
            style: theme.typeScale.bodySmall.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          for (final library in unavailableLibraries)
            _LibrarySizeRow(library: library),
        ],
        if (hasCapacityError) ...[
          SizedBox(height: theme.spacing.sm),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: onRetry,
              child: Text(l10n.mediaStorageRetry),
            ),
          ),
        ],
        if (remoteLibraries.isNotEmpty) ...[
          SizedBox(height: theme.spacing.lg),
          Divider(height: 1, color: scheme.outlineVariant),
          SizedBox(height: theme.spacing.lg),
          Semantics(
            header: true,
            child: Text(
              l10n.mediaStorageRemoteLibraries,
              style: theme.typeScale.titleSmall.copyWith(
                color: scheme.onSurface,
              ),
            ),
          ),
          SizedBox(height: theme.spacing.xs),
          Text(
            l10n.mediaStorageRemoteCaption,
            style: theme.typeScale.bodySmall.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          for (final library in remoteLibraries)
            _LibrarySizeRow(library: library),
        ],
      ],
    );
  }
}

class _VolumeStorageDetails extends StatelessWidget {
  const _VolumeStorageDetails({required this.volume});

  final VolumeStorageBar volume;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final used = volume.usedBytes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: theme.spacing.md,
          runSpacing: theme.spacing.xs,
          children: [
            Semantics(
              header: true,
              child: Text(
                volume.volumeKey,
                style: theme.typeScale.titleSmall.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            if (used != null)
              Text(
                l10n.mediaStorageTotal(volume.totalBytes.toReadableSize()),
                style: theme.typeScale.bodySmall.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        SizedBox(height: theme.spacing.sm),
        if (used == null)
          Text(
            l10n.mediaStorageCapacityUnavailable,
            style: theme.typeScale.bodyMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else ...[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: theme.spacing.md,
            runSpacing: theme.spacing.xs,
            children: [
              Text(
                l10n.mediaStorageUsed(used.toReadableSize()),
                style: theme.typeScale.bodyMedium.copyWith(
                  color: scheme.onSurface,
                ),
              ),
              Text(
                l10n.mediaStorageAvailable(
                  volume.availableBytes.toReadableSize(),
                ),
                style: theme.typeScale.bodyMedium.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          SizedBox(height: theme.spacing.sm),
          LinearProgressIndicator(
            value: used / volume.totalBytes,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            color: scheme.primary,
            backgroundColor: scheme.surfaceContainerHighest,
            semanticsLabel:
                '${volume.volumeKey}, ${l10n.mediaStorageUsed(used.toReadableSize())}',
          ),
        ],
        SizedBox(height: theme.spacing.md),
        Text(
          l10n.mediaStorageLibrarySizes,
          style: theme.typeScale.labelMedium.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        for (final library in volume.libraries)
          _LibrarySizeRow(library: library),
      ],
    );
  }
}

class _LibrarySizeRow extends StatelessWidget {
  const _LibrarySizeRow({required this.library});

  final LibraryStorageSummary library;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final size = Text(
      l10n.mediaStorageKnownSize(
        library.resourceTotalSizeKnown.toReadableSize(),
      ),
      style: theme.typeScale.bodyMedium.copyWith(
        color: scheme.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final name = Text(
      library.displayName,
      style: theme.typeScale.bodyMedium.copyWith(color: scheme.onSurface),
    );
    final unknown = library.resourceTotalSizeUnknownCount;

    return Semantics(
      container: true,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: theme.spacing.sm),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide =
                constraints.maxWidth >= 480 &&
                MediaQuery.textScalerOf(context).scale(1) <= 1.5;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: name),
                      SizedBox(width: theme.spacing.md),
                      Flexible(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: size,
                        ),
                      ),
                    ],
                  )
                else ...[
                  name,
                  SizedBox(height: theme.spacing.xs),
                  size,
                ],
                if (unknown > 0) ...[
                  SizedBox(height: theme.spacing.xs),
                  Text(
                    l10n.mediaResourceSizeUnknown(unknown),
                    textAlign: wide ? TextAlign.end : TextAlign.start,
                    style: theme.typeScale.bodySmall.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
