/// 将 [pageItems] 在页内按 Flutter ReorderCallback 约定重排后，拼回完整有序 id 列表。
///
/// [pageStart] 为当前页在 [fullOrderedIds] 中的起始下标；[pageItems] 须与
/// `fullOrderedIds.sublist(pageStart, pageStart + pageItems.length)` 集合一致
/// （顺序可不同，用于乐观 UI）。集合不一致时返回 null。
List<String>? spliceSeriesPageReorder({
  required List<String> fullOrderedIds,
  required int pageStart,
  required List<String> pageItems,
  required int oldIndex,
  required int newIndex,
}) {
  if (pageStart < 0 ||
      pageItems.isEmpty ||
      pageStart + pageItems.length > fullOrderedIds.length) {
    return null;
  }
  final List<String> slice = fullOrderedIds.sublist(
    pageStart,
    pageStart + pageItems.length,
  );
  if (!_sameIdSet(slice, pageItems)) {
    return null;
  }
  final List<String> reorderedPage = _applyReorder(
    pageItems,
    oldIndex,
    newIndex,
  );
  return <String>[
    ...fullOrderedIds.sublist(0, pageStart),
    ...reorderedPage,
    ...fullOrderedIds.sublist(pageStart + pageItems.length),
  ];
}

List<T> _applyReorder<T>(List<T> items, int oldIndex, int newIndex) {
  if (items.isEmpty ||
      oldIndex < 0 ||
      oldIndex >= items.length ||
      newIndex < 0 ||
      newIndex > items.length) {
    return List<T>.of(items);
  }
  final List<T> next = List<T>.of(items);
  int target = newIndex;
  if (oldIndex < target) {
    target -= 1;
  }
  final T moved = next.removeAt(oldIndex);
  next.insert(target, moved);
  return next;
}

bool _sameIdSet(List<String> a, List<String> b) {
  if (a.length != b.length) {
    return false;
  }
  final Set<String> left = a.toSet();
  if (left.length != a.length) {
    return false;
  }
  return left.length == b.toSet().length && left.containsAll(b);
}
