import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/series/public/providers/series_repository_providers.dart';
import 'package:eromi/shared/application/contracts/find_series_item_membership_query.dart';

FindSeriesItemMembershipQuery createFindSeriesItemMembershipQuery(Ref ref) =>
    ref.read(seriesRepoProvider).findMembershipByComicId;
