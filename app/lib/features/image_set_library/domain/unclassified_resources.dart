/// Aggregated Unclassified resource counts for one Image set library (ADR-0071).
class UnclassifiedResourcesSummary {
  const UnclassifiedResourcesSummary({
    required this.libraryId,
    required this.total,
    required this.rootCount,
    required this.underSetCount,
  });

  final String libraryId;
  final int total;
  final int rootCount;
  final int underSetCount;
}

/// Cross-library rollup for Media overview.
class UnclassifiedResourcesMediaTotals {
  const UnclassifiedResourcesMediaTotals({
    required this.total,
    required this.rootCount,
    required this.underSetCount,
    required this.libraryCount,
  });

  final int total;
  final int rootCount;
  final int underSetCount;
  final int libraryCount;

  static const UnclassifiedResourcesMediaTotals empty =
      UnclassifiedResourcesMediaTotals(
        total: 0,
        rootCount: 0,
        underSetCount: 0,
        libraryCount: 0,
      );
}
