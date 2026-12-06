import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';

/// Cached resource sizes for one library; not allocated disk blocks.
class LibraryStorageSummary {
  const LibraryStorageSummary({
    required this.libraryId,
    required this.displayName,
    required this.resourceTotalSizeKnown,
    this.resourceTotalSizeUnknownCount = 0,
  });

  final String libraryId;
  final String displayName;
  final int resourceTotalSizeKnown;
  final int resourceTotalSizeUnknownCount;
}

/// System volume capacity with separate cached library resource summaries.
class VolumeStorageBar {
  const VolumeStorageBar({
    required this.volumeKey,
    required this.totalBytes,
    required this.availableBytes,
    required this.libraries,
  });

  final String volumeKey;
  final int totalBytes;
  final int availableBytes;
  final List<LibraryStorageSummary> libraries;

  bool get hasValidCapacity =>
      totalBytes > 0 && availableBytes >= 0 && availableBytes <= totalBytes;

  int? get usedBytes => hasValidCapacity ? totalBytes - availableBytes : null;
}

class LibraryVolumeContribution {
  const LibraryVolumeContribution({
    required this.library,
    required this.resourceTotalSizeKnown,
    this.resourceTotalSizeUnknownCount = 0,
    required this.volume,
  });

  final LocalLibrary library;
  final int resourceTotalSizeKnown;
  final int resourceTotalSizeUnknownCount;
  final VolumeSpace volume;
}

/// Groups local library contributions by [VolumeSpace.volumeKey].
List<VolumeStorageBar> groupVolumeStorageBars(
  Iterable<LibraryVolumeContribution> contributions,
) {
  final Map<String, _VolumeAccumulator> byKey = <String, _VolumeAccumulator>{};
  for (final LibraryVolumeContribution row in contributions) {
    final String key = row.volume.volumeKey;
    final _VolumeAccumulator bucket = byKey.putIfAbsent(
      key,
      () => _VolumeAccumulator(
        volumeKey: key,
        totalBytes: row.volume.totalBytes,
        availableBytes: row.volume.availableBytes,
      ),
    );
    bucket.libraries.add(
      LibraryStorageSummary(
        libraryId: row.library.libraryId,
        displayName: localLibraryDisplayName(row.library),
        resourceTotalSizeKnown: row.resourceTotalSizeKnown,
        resourceTotalSizeUnknownCount: row.resourceTotalSizeUnknownCount,
      ),
    );
  }
  final List<VolumeStorageBar> bars = byKey.values
      .map(
        (_VolumeAccumulator bucket) => VolumeStorageBar(
          volumeKey: bucket.volumeKey,
          totalBytes: bucket.totalBytes,
          availableBytes: bucket.availableBytes,
          libraries: List<LibraryStorageSummary>.unmodifiable(bucket.libraries),
        ),
      )
      .toList();
  bars.sort(
    (VolumeStorageBar a, VolumeStorageBar b) =>
        a.volumeKey.toLowerCase().compareTo(b.volumeKey.toLowerCase()),
  );
  return List<VolumeStorageBar>.unmodifiable(bars);
}

class _VolumeAccumulator {
  _VolumeAccumulator({
    required this.volumeKey,
    required this.totalBytes,
    required this.availableBytes,
  });

  final String volumeKey;
  final int totalBytes;
  final int availableBytes;
  final List<LibraryStorageSummary> libraries = <LibraryStorageSummary>[];
}
