import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/public/providers/comic_cover_providers.dart';
import 'package:eromi/features/reading_history/domain/reading_history_section_counts.dart';
import 'package:eromi/features/reading_history/presentation/models/history_card_item.dart';
import 'package:eromi/features/reading_history/presentation/patterns/history/history_browse_page.dart';
import 'package:eromi/features/reading_history/presentation/view_models/history_load_more_throttle.dart';
import 'package:eromi/features/reading_history/presentation/view_models/history_paged_feed_notifier.dart';
import 'package:eromi/features/reading_history/presentation/view_models/history_paged_feed_state.dart';
import 'package:eromi/features/reading_history/presentation/views/history_page_actions.dart';
import 'package:eromi/features/reading_history/presentation/widgets/history_list_item.dart';
import 'package:eromi/shared/ui/layout/app_shell_navigation.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/navigation/pop_or_go_home.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

const double _kHistoryLoadMoreThreshold = 400;

/// Feed-global cover indices for [CoverViewportScopes.readingHistory].
@visibleForTesting
Map<String, int> historyCoverIndexByComicId(List<HistoryCardItem> items) {
  return <String, int>{
    for (int i = 0; i < items.length; i++) items[i].comicId: i,
  };
}

/// 生产路由 `/history`：分页 feed + browse 壳。
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  DateTime? _lastLoadMoreAttemptAt;
  late final TextEditingController _searchController;
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'historySearch');
  bool _coversArmed = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _coversArmed) {
        return;
      }
      setState(() => _coversArmed = true);
    });
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification) {
      return false;
    }
    final ScrollMetrics metrics = notification.metrics;
    if (metrics.maxScrollExtent <= 0) {
      return false;
    }
    final bool nearBottom =
        metrics.pixels >= metrics.maxScrollExtent - _kHistoryLoadMoreThreshold;
    if (!nearBottom) {
      return false;
    }
    final DateTime now = DateTime.now();
    if (!shouldAttemptHistoryLoadMore(
      lastAttemptAt: _lastLoadMoreAttemptAt,
      now: now,
    )) {
      return false;
    }
    _lastLoadMoreAttemptAt = now;
    unawaited(ref.read(historyPagedFeedNotifierProvider.notifier).loadMore());
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final Object? loadError = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.hasError && !async.hasValue ? async.error : null,
      ),
    );

    return PageSearchShortcut(
      focusNode: _searchFocusNode,
      child: M3ETheme(
        data: withAppFontFamily(M3ETheme.of(context)),
        child: loadError != null
            ? Center(
                child: Text(
                  context.l10n.shellLoadFailed,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            : NotificationListener<ScrollNotification>(
                onNotification: _onScrollNotification,
                child: _HistoryBrowseFeed(
                  searchController: _searchController,
                  searchFocusNode: _searchFocusNode,
                  coversArmed: _coversArmed,
                ),
              ),
      ),
    );
  }
}

/// 仅订阅列表与分页 UI 相关字段，避免 `isLoadingMore` 触发整页 rebuild。
class _HistoryBrowseFeed extends ConsumerWidget {
  const _HistoryBrowseFeed({
    required this.searchController,
    required this.searchFocusNode,
    required this.coversArmed,
  });

  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final bool coversArmed;

  void _handleSearchChanged(WidgetRef ref, String value) {
    ref.read(historyPagedFeedNotifierProvider.notifier).setKeyword(value);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool initialLoading = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.isLoading && !async.hasValue,
      ),
    );
    final List<HistoryCardItem> items = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.asData?.value.items ?? const <HistoryCardItem>[],
      ),
    );
    final int totalCount = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.asData?.value.totalCount ?? 0,
      ),
    );
    final String keyword = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.asData?.value.keyword ?? '',
      ),
    );
    final bool isLoadingMore = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.asData?.value.isLoadingMore ?? false,
      ),
    );
    final ReadingHistorySectionCounts sectionCounts = ref.watch(
      historyPagedFeedNotifierProvider.select(
        (AsyncValue<HistoryPagedFeedState> async) =>
            async.asData?.value.sectionCounts ??
            ReadingHistorySectionCounts.zero,
      ),
    );

    final Map<String, int> coverIndexById = historyCoverIndexByComicId(items);
    final bool hasSearchQuery = keyword.isNotEmpty;

    return HistoryBrowsePage<HistoryCardItem>(
      items: items,
      totalCount: totalCount,
      sectionCounts: sectionCounts,
      lastReadTimeOf: (HistoryCardItem item) => item.lastReadTime,
      isLoadingMore: isLoadingMore,
      isInitialLoading: initialLoading,
      useLabBrowseCanvas: true,
      onOpenNavigation: appShellPageNavigationOpener(context),
      onBack: () => popOrGoHome(context),
      onClearAll: () => clearAllReadingHistory(context, ref),
      emptyMessage: hasSearchQuery ? context.l10n.historyNoMatch : null,
      searchField: AppDenseSearchBar(
        controller: searchController,
        focusNode: searchFocusNode,
        hintText: '',
        matchCountLabel: hasSearchQuery
            ? context.l10n.filterResultCount(totalCount)
            : null,
        onChanged: (String value) => _handleSearchChanged(ref, value),
      ),
      itemBuilder: (BuildContext context, HistoryCardItem item) {
        return HistoryListItem(
          key: ValueKey<String>(item.comicId),
          item: item,
          gridIndex: coverIndexById[item.comicId],
          coverViewportScope: coversArmed
              ? CoverViewportScopes.readingHistory
              : null,
          deferCoverLoad: !coversArmed,
          onDeleteRecord: () => deleteReadingHistoryRecord(
            context: context,
            ref: ref,
            comicId: item.comicId,
          ),
        );
      },
    );
  }
}
