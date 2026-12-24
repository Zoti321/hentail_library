import 'package:eromi/shared/domain/models/value_objects/series_item_membership.dart';

typedef PersistSeriesItemSortCommand = Future<bool> Function({
  required String comicId,
  required SeriesItemMembership seed,
  required double sortOrder,
  required bool draftLocked,
});
