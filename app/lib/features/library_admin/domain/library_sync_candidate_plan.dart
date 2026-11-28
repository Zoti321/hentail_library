/// Comic library sync dry-run plan (ADR-0073). Mapped from FRB DTOs in adapters.
enum PathMigrationPairStatus { pending, confirmed, rejected }

PathMigrationPairStatus pathMigrationPairStatusFromWire(String raw) {
  return switch (raw) {
    'confirmed' => PathMigrationPairStatus.confirmed,
    'rejected' => PathMigrationPairStatus.rejected,
    _ => PathMigrationPairStatus.pending,
  };
}

class SyncPlanComicRef {
  const SyncPlanComicRef({required this.comicId, required this.path});

  final String comicId;
  final String path;
}

class SyncPlanMigration {
  const SyncPlanMigration({
    required this.fromComicId,
    required this.toComicId,
    required this.fromPath,
    required this.toPath,
    required this.resourceType,
    required this.digest,
  });

  final String fromComicId;
  final String toComicId;
  final String fromPath;
  final String toPath;
  final String resourceType;
  final String digest;
}

class SyncPlanAmbiguousPair {
  const SyncPlanAmbiguousPair({
    required this.fromComicId,
    required this.toComicId,
    required this.fromPath,
    required this.toPath,
    required this.status,
  });

  final String fromComicId;
  final String toComicId;
  final String fromPath;
  final String toPath;
  final PathMigrationPairStatus status;

  SyncPlanAmbiguousPair copyWith({PathMigrationPairStatus? status}) {
    return SyncPlanAmbiguousPair(
      fromComicId: fromComicId,
      toComicId: toComicId,
      fromPath: fromPath,
      toPath: toPath,
      status: status ?? this.status,
    );
  }
}

class SyncPlanAmbiguousBucket {
  const SyncPlanAmbiguousBucket({
    required this.resourceType,
    required this.digest,
    required this.pairs,
  });

  final String resourceType;
  final String digest;
  final List<SyncPlanAmbiguousPair> pairs;

  SyncPlanAmbiguousBucket copyWith({List<SyncPlanAmbiguousPair>? pairs}) {
    return SyncPlanAmbiguousBucket(
      resourceType: resourceType,
      digest: digest,
      pairs: pairs ?? this.pairs,
    );
  }
}

class LibrarySyncCandidatePlan {
  const LibrarySyncCandidatePlan({
    required this.libraryId,
    required this.adds,
    required this.removes,
    required this.eligibleMigrations,
    required this.ambiguousMigrations,
    required this.confirmedMigrations,
  });

  final String libraryId;
  final List<SyncPlanComicRef> adds;
  final List<SyncPlanComicRef> removes;
  final List<SyncPlanMigration> eligibleMigrations;
  final List<SyncPlanAmbiguousBucket> ambiguousMigrations;
  final List<SyncPlanMigration> confirmedMigrations;

  int get pendingAmbiguousPairCount {
    var count = 0;
    for (final SyncPlanAmbiguousBucket bucket in ambiguousMigrations) {
      for (final SyncPlanAmbiguousPair pair in bucket.pairs) {
        if (pair.status == PathMigrationPairStatus.pending) {
          count += 1;
        }
      }
    }
    return count;
  }

  bool get hasPendingAmbiguous => pendingAmbiguousPairCount > 0;

  bool get isEmptyPlan =>
      adds.isEmpty &&
      removes.isEmpty &&
      eligibleMigrations.isEmpty &&
      confirmedMigrations.isEmpty &&
      ambiguousMigrations.every(
        (SyncPlanAmbiguousBucket bucket) => bucket.pairs.isEmpty,
      );

  LibrarySyncCandidatePlan withPairStatus({
    required String fromComicId,
    required String toComicId,
    required PathMigrationPairStatus status,
  }) {
    final List<SyncPlanAmbiguousBucket> next = ambiguousMigrations
        .map((SyncPlanAmbiguousBucket bucket) {
          final List<SyncPlanAmbiguousPair> pairs = bucket.pairs.map((
            SyncPlanAmbiguousPair pair,
          ) {
            if (pair.fromComicId == fromComicId &&
                pair.toComicId == toComicId) {
              return pair.copyWith(status: status);
            }
            return pair;
          }).toList();
          return bucket.copyWith(pairs: pairs);
        })
        .toList();
    return LibrarySyncCandidatePlan(
      libraryId: libraryId,
      adds: adds,
      removes: removes,
      eligibleMigrations: eligibleMigrations,
      ambiguousMigrations: next,
      confirmedMigrations: confirmedMigrations,
    );
  }
}
