export 'package:hentai_library/features/home/domain/home_library_stat.dart';

enum HomeLibraryAlertKind {
  remoteUnreachable,
  syncFailed,
  staleSync,
  pendingResourcesDetected,
}

/// Home library alert（sync 健康摘要 + Probe 合并）。
class HomeLibraryAlert {
  const HomeLibraryAlert({
    required this.libraryId,
    required this.displayName,
    required this.kind,
    this.lastSuccessAt,
    this.lastErrorMessage,
    this.staleDays,
    this.pendingResourceCount,
    this.pendingAddedCount,
    this.pendingChangedCount,
  });

  final String libraryId;
  final String displayName;
  final HomeLibraryAlertKind kind;
  final DateTime? lastSuccessAt;
  final String? lastErrorMessage;
  final int? staleDays;
  final int? pendingResourceCount;
  final int? pendingAddedCount;
  final int? pendingChangedCount;

  String dismissKey() => '$libraryId:${kind.name}';

  /// Fingerprint of alert payload; dismiss is ignored when this changes.
  String dismissFingerprint() {
    return switch (kind) {
      HomeLibraryAlertKind.pendingResourcesDetected =>
        'probe:${pendingResourceCount ?? 0}:${pendingAddedCount ?? 0}:${pendingChangedCount ?? 0}',
      _ =>
        'sync:${lastSuccessAt?.millisecondsSinceEpoch ?? 0}:${lastErrorMessage ?? ''}',
    };
  }
}

class LibraryProbeResult {
  const LibraryProbeResult({
    required this.libraryId,
    required this.addedCount,
    required this.changedCount,
    required this.removedCount,
    required this.unreachable,
    this.errorMessage,
    required this.probedAt,
    required this.baselineMissing,
  });

  final String libraryId;
  final int addedCount;
  final int changedCount;
  final int removedCount;
  final bool unreachable;
  final String? errorMessage;
  final DateTime probedAt;
  final bool baselineMissing;

  int get pendingCount => addedCount + changedCount;
}
