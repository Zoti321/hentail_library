import 'package:hentai_library/features/comic_trash/domain/trashed_comic.dart';

/// Comic purge 目标中 Local / Remote 的数量（决定确认文案与勾选闸门）。
typedef PurgeTargetCounts = ({int local, int remote});

PurgeTargetCounts countPurgeTargets(Iterable<TrashedComic> items) {
  int local = 0;
  int remote = 0;
  for (final TrashedComic item in items) {
    if (item.isRemote) {
      remote++;
    } else {
      local++;
    }
  }
  return (local: local, remote: remote);
}

/// Comic purge 确认前的影响预览（路径样本 / 计数 / Local Resource total size）。
///
/// 由回收站列表事实在客户端聚合；不发明第二套 purge dry-run API。
class PurgeImpactPreview {
  const PurgeImpactPreview({
    required this.counts,
    required this.localBytesKnown,
    required this.localUnknownSizeCount,
    required this.samplePaths,
    required this.affectedTotal,
    required this.pathsTruncated,
    required this.sizeFromPartialLoad,
  });

  final PurgeTargetCounts counts;

  /// Local 项已知字节合计（`resourceSize > 0`）；Remote 不计入磁盘释放。
  final int localBytesKnown;

  /// Local 项 `resourceSize <= 0`（未知大小）数量。
  final int localUnknownSizeCount;

  /// 受影响 Path 样本（中间省略由 UI 处理）。
  final List<String> samplePaths;

  /// 本次 purge 目标总数（可大于 [samplePaths] / 已加载项）。
  final int affectedTotal;

  final bool pathsTruncated;

  /// 体积仅基于已提供/已加载项（例如「全部永久删除」尚未拉全部分页）。
  final bool sizeFromPartialLoad;

  bool get hasLocalDiskImpact => counts.local > 0;
}

/// 从 trash 列表项聚合 purge 影响预览。
///
/// [counts] / [affectedTotal] 可覆盖「全部永久删除」场景的权威计数；
/// 体积仍只对 [items] 求和。
PurgeImpactPreview buildPurgeImpactPreview(
  Iterable<TrashedComic> items, {
  PurgeTargetCounts? counts,
  int? affectedTotal,
  int pathSampleLimit = 8,
}) {
  assert(pathSampleLimit > 0, 'pathSampleLimit must be positive');
  final List<TrashedComic> list = items.toList(growable: false);
  final PurgeTargetCounts resolvedCounts = counts ?? countPurgeTargets(list);
  final int total = affectedTotal ?? list.length;

  int localBytesKnown = 0;
  int localUnknownSizeCount = 0;
  for (final TrashedComic item in list) {
    if (item.isRemote) {
      continue;
    }
    final int size = item.comic.resourceSize;
    if (size <= 0) {
      localUnknownSizeCount++;
    } else {
      localBytesKnown += size;
    }
  }

  final int sampleCount = list.length < pathSampleLimit
      ? list.length
      : pathSampleLimit;
  final List<String> samplePaths = <String>[
    for (int i = 0; i < sampleCount; i++) list[i].comic.path,
  ];

  return PurgeImpactPreview(
    counts: resolvedCounts,
    localBytesKnown: localBytesKnown,
    localUnknownSizeCount: localUnknownSizeCount,
    samplePaths: samplePaths,
    affectedTotal: total,
    pathsTruncated: total > samplePaths.length,
    sizeFromPartialLoad: total > list.length,
  );
}

/// Comic purge 确认框文案分支。
enum PurgeConfirmCopy {
  singleLocal,
  singleRemote,
  batchLocal,
  batchRemote,
  mixed,
}

PurgeConfirmCopy purgeConfirmCopyFor(PurgeTargetCounts counts) {
  final int total = counts.local + counts.remote;
  if (counts.local > 0 && counts.remote > 0) {
    return PurgeConfirmCopy.mixed;
  }
  if (counts.remote > 0) {
    return total == 1
        ? PurgeConfirmCopy.singleRemote
        : PurgeConfirmCopy.batchRemote;
  }
  return total == 1
      ? PurgeConfirmCopy.singleLocal
      : PurgeConfirmCopy.batchLocal;
}

/// Comic purge 一律需要勾选闸门（ADR-0023）；Local / Remote 文案由对话框分支。
bool purgeRequiresAcknowledgement(PurgeTargetCounts counts) =>
    counts.local + counts.remote > 0;

/// Comic purge 结果汇总 toast 分支。
enum PurgeSummaryKind { nothing, allSucceeded, partial, allFailed }

PurgeSummaryKind purgeSummaryKindFor(ComicPurgeResult result) {
  if (result.succeeded <= 0 && result.failed <= 0) {
    return PurgeSummaryKind.nothing;
  }
  if (result.failed <= 0) {
    return PurgeSummaryKind.allSucceeded;
  }
  if (result.succeeded <= 0) {
    return PurgeSummaryKind.allFailed;
  }
  return PurgeSummaryKind.partial;
}
