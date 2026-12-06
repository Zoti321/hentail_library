import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/series/application/reorder_series_page_items_use_case.dart';
import 'package:hentai_library/features/series/presentation/providers/series_repository_providers.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_bus_providers.dart';

final Provider<ReorderSeriesPageItemsUseCase>
reorderSeriesPageItemsUseCaseProvider = Provider<ReorderSeriesPageItemsUseCase>(
  (Ref ref) => ReorderSeriesPageItemsUseCase(
    repository: ref.watch(seriesRepoProvider),
    events: ref.watch(domainEventBusProvider),
  ),
);
