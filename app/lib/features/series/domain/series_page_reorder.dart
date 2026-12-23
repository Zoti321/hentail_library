/// Flutter reports the insertion slot before removal. A move can only be
/// applied to the exact order the user saw, even if membership is unchanged.
List<T>? reorderSeriesPage<T>(List<T> items, int oldIndex, int newIndex) {
  if (oldIndex < 0 ||
      oldIndex >= items.length ||
      newIndex < 0 ||
      newIndex > items.length) {
    return null;
  }
  final int target = newIndex > oldIndex ? newIndex - 1 : newIndex;
  if (target == oldIndex) return items;
  final List<T> next = List<T>.of(items);
  final T moved = next.removeAt(oldIndex);
  next.insert(target, moved);
  return next;
}

List<String>? spliceSeriesPageReorder({
  required List<String> fullOrderedIds,
  required int pageStart,
  required List<String> pageItems,
  required int oldIndex,
  required int newIndex,
}) {
  if (pageStart < 0 ||
      pageStart > fullOrderedIds.length - pageItems.length ||
      fullOrderedIds.toSet().length != fullOrderedIds.length) {
    return null;
  }
  for (int i = 0; i < pageItems.length; i++) {
    if (pageItems[i] != fullOrderedIds[pageStart + i]) return null;
  }
  final List<String>? moved = reorderSeriesPage(pageItems, oldIndex, newIndex);
  if (moved == null) return null;
  if (identical(moved, pageItems)) return fullOrderedIds;
  return List<String>.of(fullOrderedIds)..setAll(pageStart, moved);
}
