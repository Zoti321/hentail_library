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
import 'package:hentai_library/shared/presentation/providers/browse_library_scope_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/views/library/library_filter_reset_actions.dart';

/// 库页筛选排序面板（MD3E）：compact / medium 为底部 sheet（全屏展开），expanded+ 为侧边 sheet。
///
/// 即时生效，无底部「应用」按钮；正文为 [LibraryFilterSortContent]。
abstract final class LibraryFilterSortSheet {
  LibraryFilterSortSheet._();

  static Future<void> show(BuildContext context) {
    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final AppLocalizations l10n = context.l10n;
    final OverlayRouteScopeSnapshot scope = OverlayRouteScopeSnapshot.capture(
      context,
    );
    final M3EThemeData m3e = withAppFontFamily(M3ETheme.of(context));
    final String title = l10n.libraryFilterSortTooltip;
    final Widget body = OverlayRouteScope(
      scope: scope,
      child: M3ETheme(data: m3e, child: const LibraryFilterSortContent()),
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
  const LibraryFilterSortContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool isCustomized = ref.watch(
      libraryPageFacadeProvider.select(
        (LibraryPageFacadeState state) => state.isFilterSortCustomized,
      ),
    );
    final AppLocalizations l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: kLibrarySortSectionInset,
            ),
            child: LibraryFilterResetActions.panel(
              key: ValueKey((
                ref.watch(browseLibraryIdProvider),
                ref.watch(
                  libraryPageFacadeProvider.select(
                    (state) => state.displayTarget,
                  ),
                ),
              )),
              enabled: isCustomized,
            ),
          ),
          const SizedBox(height: 8),
          const LibraryFilterSection(),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: kLibrarySortSectionInset),
            child: Text(
              l10n.libraryGroupSection,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const LibraryGroupingSection(),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: kLibrarySortSectionInset),
            child: Text(
              l10n.librarySortSection,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          const LibrarySortSection(),
        ],
      ),
    );
  }
}
