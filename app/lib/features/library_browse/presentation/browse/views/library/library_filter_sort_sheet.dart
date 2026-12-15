import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_filter_details.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_page_facade_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_filter_section.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_grouping_section.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_sort_section.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_tab_filter_sort_providers.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_age_restriction_filter.dart';

/// 库页筛选排序面板（MD3E）：compact / medium 为底部 sheet（全屏展开），expanded+ 为侧边 sheet。
///
/// 即时生效，无底部「应用」按钮；正文为 [LibraryFilterSortContent]。
abstract final class LibraryFilterSortSheet {
  LibraryFilterSortSheet._();

  static Future<void> show(BuildContext context, {String? initialSection}) {
    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final AppLocalizations l10n = context.l10n;
    final OverlayRouteScopeSnapshot scope = OverlayRouteScopeSnapshot.capture(
      context,
    );
    final M3EThemeData m3e = withAppFontFamily(M3ETheme.of(context));
    final String title = l10n.libraryFilterSortTooltip;
    final Widget body = OverlayRouteScope(
      scope: scope,
      child: M3ETheme(
        data: m3e,
        child: LibraryFilterSortContent(initialSection: initialSection),
      ),
    );

    if (libraryFilterSortPrefersBottomSheetForViewport(viewportWidth)) {
      return M3EBottomSheet.show<void>(
        context,
        useRootNavigator: true,
        expandToFullScreen: true,
        // 全屏头（含标题）仅在 fullScreen detent 可见；直接以全屏打开。
        initialValue: M3EBottomSheetValue.fullScreen,
        fullScreenTitle: title,
        theme: m3e.bottomSheetTheme,
        builder: (BuildContext sheetContext) {
          return PrimaryScrollController.none(
            child: SingleChildScrollView(child: body),
          );
        },
      );
    }

    return M3ESideSheet.show<void>(
      context,
      title: title,
      width: libraryFilterSortSideSheetWidthForViewport(viewportWidth),
      detached: libraryFilterSortSideSheetDetachedForViewport(viewportWidth),
      theme: libraryFilterSortSideSheetTheme(m3e),
      scrollable: true,
      useRootNavigator: true,
      body: body,
    );
  }
}

/// 筛选排序面板正文：重置按钮 + 筛选 / 分组 / 排序三区（不含外层滚动与 Drawer 外壳）。
class LibraryFilterSortContent extends ConsumerWidget {
  const LibraryFilterSortContent({super.key, this.initialSection});
  final String? initialSection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final target = ref.watch(
      libraryPageFacadeProvider.select((state) => state.displayTarget),
    );
    final count = ref.watch(libraryFilterCountProvider(target));
    final ageRestricted =
        ref.watch(libraryActiveAgeRestrictionFilterProvider) !=
        LibraryAgeRestrictionFilter.unrestricted;
    final bool isCustomized = ref.watch(
      libraryPageFacadeProvider.select(
        (LibraryPageFacadeState state) => state.isFilterSortCustomized,
      ),
    );
    final AppLocalizations l10n = context.l10n;
    final details = LibraryFilterDetails(l10n, ref, target, panel: true);
    return LibraryFilterPanelScope(
      initialSection: initialSection,
      summaries: details.summaries,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: kLibrarySortSectionInset,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    count > 0
                        ? l10n.libraryFilterCount(count)
                        : l10n.libraryFilterSection,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  if (ageRestricted)
                    Text(
                      l10n.libraryClearAgeWarning,
                      style: TextStyle(color: cs.error),
                    ),
                  if (details.picks.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final pick in details.picks)
                          ActionChip(
                            avatar: const Icon(Icons.close, size: 16),
                            label: Text(
                              pick.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                            tooltip: l10n.libraryRemoveSelection(pick.label),
                            onPressed: pick.remove,
                          ),
                      ],
                    ),
                  if (isCustomized)
                    Wrap(
                      children: [
                        if (count > 0)
                          TextButton(
                            onPressed: ref
                                .read(libraryPageFacadeProvider.notifier)
                                .clearFilters,
                            child: Text(l10n.libraryClearFilters),
                          ),
                        TextButton(
                          onPressed: () => ref
                              .read(libraryPageFacadeProvider.notifier)
                              .resetFilters(),
                          child: Text(l10n.libraryResetAllFilters),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const LibraryFilterSection(),
            LibraryFilterAccordion(
              title: l10n.libraryGroupSection,
              child: const LibraryGroupingSection(),
            ),
            LibraryFilterAccordion(
              title: l10n.librarySortSection,
              child: const LibrarySortSection(),
            ),
          ],
        ),
      ),
    );
  }
}

class LibraryFilterSummary extends ConsumerWidget {
  const LibraryFilterSummary({super.key, required this.target});
  final LibraryDisplayTarget target;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = LibraryFilterDetails(context.l10n, ref, target);
    final entries = details.summaries.entries;
    if (entries.isEmpty) return const SizedBox.shrink();
    final compact = libraryFilterSortPrefersBottomSheetForViewport(
      MediaQuery.sizeOf(context).width,
    );
    final limit = compact ? 2 : entries.length;
    return Wrap(
      spacing: 6,
      children: [
        for (final entry in entries.take(limit))
          ActionChip(
            label: Text(
              '${entry.key} · ${entry.value}',
              overflow: TextOverflow.ellipsis,
            ),
            onPressed: () =>
                LibraryFilterSortSheet.show(context, initialSection: entry.key),
          ),
        if (entries.length > limit)
          ActionChip(
            label: Text(
              context.l10n.libraryMoreConditions(entries.length - limit),
            ),
            onPressed: () => LibraryFilterSortSheet.show(context),
          ),
      ],
    );
  }
}
