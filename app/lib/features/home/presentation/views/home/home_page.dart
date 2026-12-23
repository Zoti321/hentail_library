import 'dart:async';

import 'package:hentai_library/shared/application/product_ui_flags.dart';
import 'package:hentai_library/shared/domain/library/library_age_restriction_filter.dart';
import 'package:hentai_library/shared/presentation/providers/catalog_state_providers.dart';

import 'package:flutter/material.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_visibility_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:hentai_library/features/home/presentation/views/home/home_layout.dart';
import 'package:hentai_library/features/reading_stats/public.dart';
import 'package:hentai_library/shared/ui/layout/app_shell_navigation.dart';
import 'package:hentai_library/shared/ui/patterns/home/home_aggregate_counts.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

export 'package:hentai_library/features/home/presentation/views/home/home_layout.dart';

/// 生产首页入口：把 provider 数据组装为 [HomeLayout]。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.libraryManagementSection});

  /// 由 bootstrap 注入的库管理面板（避免 home → library_admin，ADR-0045）。
  final Widget? libraryManagementSection;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  /// Cached before unmount: Riverpod 3 forbids WidgetRef in [dispose].
  late final HomePageVisible _visibility;

  @override
  void initState() {
    super.initState();
    _visibility = ref.read(homePageVisibleProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _visibility.setVisible(true);
      }
    });
  }

  @override
  void dispose() {
    // Defer: Riverpod forbids mutating providers during dispose/unmount.
    final HomePageVisible visibility = _visibility;
    unawaited(Future<void>.microtask(() => visibility.setVisible(false)));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final countsState = ref.watch(homePageCountsStreamProvider);
    final activity = ref.watch(readingActivityStatsStreamProvider);
    // The throttled stream can carry a previous value across an age change.
    // Only reuse data owned by the currently visible scope during recovery.
    final counts =
        countsState.hasValue && (countsState.isLoading || countsState.hasError)
        ? ref
              .watch(
                homePageCountsProvider(
                  ref.watch(libraryComicAgeRestrictionStateProvider) ==
                      LibraryAgeRestrictionFilter.allAges,
                ),
              )
              .value
        : countsState.value;
    return HomeLayout(
      aggregateCounts: counts == null
          ? null
          : HomeAggregateCounts(
              comicCount: counts.comicCount,
              seriesCount: counts.seriesCount,
              authorCount: counts.authorCount,
              parodyCount: counts.parodyCount,
              characterCount: counts.characterCount,
              tagCount: counts.tagCount,
            ),
      activityStats: activity.value,
      onRetryCounts: countsState.hasError
          ? () {
              final excludeR18 =
                  ref.read(libraryComicAgeRestrictionStateProvider) ==
                  LibraryAgeRestrictionFilter.allAges;
              ref.invalidate(homePageCountsProvider(excludeR18));
              ref.invalidate(homePageCountsStreamProvider);
            }
          : null,
      onRetryActivity: activity.hasError
          ? () {
              ref.invalidate(readingActivityStatsProvider);
              ref.invalidate(readingActivityStatsStreamProvider);
            }
          : null,
      onOpenNavigation: appShellPageNavigationOpener(context),
      // 媒体与管理 tab：push + Shell fade-through，返回可走 reverse。
      onOpenMedia: () => ref.read(appNavigatorProvider).pushMedia(),
      onOpenCollections: kComicCollectionUiEnabled
          ? () => ref.read(appNavigatorProvider).pushCollections()
          : null,
      onOpenAuthors: () =>
          ref.read(appNavigatorProvider).pushMetadata(tab: 'authors'),
      onOpenParodies: () =>
          ref.read(appNavigatorProvider).pushMetadata(tab: 'parodies'),
      onOpenCharacters: () =>
          ref.read(appNavigatorProvider).pushMetadata(tab: 'characters'),
      onOpenTags: () =>
          ref.read(appNavigatorProvider).pushMetadata(tab: 'tags'),
      libraryManagementSection:
          widget.libraryManagementSection ?? const SizedBox.shrink(),
    );
  }
}
