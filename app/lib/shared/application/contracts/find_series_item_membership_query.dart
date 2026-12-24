import 'package:eromi/shared/domain/models/value_objects/series_item_membership.dart';

typedef FindSeriesItemMembershipQuery = Future<SeriesItemMembership?> Function(
  String comicId,
);
