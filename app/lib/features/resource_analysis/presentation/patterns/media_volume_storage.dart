import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';

/// One library segment on a volume storage bar (catalog known bytes).
class LibraryStorageSegment {
  const LibraryStorageSegment({
    required this.libraryId,
    required this.displayName,
    required this.resourceTotalSizeKnown,
  });

  final String libraryId;
  final String displayName;
  final int resourceTotalSizeKnown;
}

/// Per-volume bar: library segments over [totalBytes] capacity.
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
  final List<LibraryStorageSegment> libraries;

  int get librariesBytes => libraries.fold<int>(
    0,
    (int sum, LibraryStorageSegment segment) =>
        sum + segment.resourceTotalSizeKnown,
  );
}

class LibraryVolumeContribution {
  const LibraryVolumeContribution({
    required this.library,
    required this.resourceTotalSizeKnown,
    required this.volume,
  });

  final LocalLibrary library;
  final int resourceTotalSizeKnown;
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
      LibraryStorageSegment(
        libraryId: row.library.libraryId,
        displayName: localLibraryDisplayName(row.library),
        resourceTotalSizeKnown: row.resourceTotalSizeKnown,
      ),
    );
  }
  final List<VolumeStorageBar> bars = byKey.values
      .map(
        (_VolumeAccumulator bucket) => VolumeStorageBar(
          volumeKey: bucket.volumeKey,
          totalBytes: bucket.totalBytes,
          availableBytes: bucket.availableBytes,
          libraries: List<LibraryStorageSegment>.unmodifiable(bucket.libraries),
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
  final List<LibraryStorageSegment> libraries = <LibraryStorageSegment>[];
}
