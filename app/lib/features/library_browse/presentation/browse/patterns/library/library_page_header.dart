import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/domain/models/value_objects/library_tab_page_size_settings.dart'
    show kLibraryPageSizeOptions;
import 'package:material_3_expressive/material_3_expressive.dart';

/// 漫画库粘滞页头：标题 + 操作（与 [LibraryBrowseLayout] 一致）。
///
/// 漫画 / 系列切换在 [LibraryCatalogToolbar]，随列表滚动，不在本组件内。
class LibraryPageHeader extends StatelessWidget {
  const LibraryPageHeader({
    super.key,
    this.title,
    this.onFilterSort,
    this.overflowMenuEntries = const <M3EMenuNode>[],
    this.pageSize,
    this.onPageSizeChanged,
    this.pageSizeOptions = kLibraryPageSizeOptions,
    this.filterSortActive = false,
    this.filterCount = 0,
  });

  /// Defaults to [AppLocalizations.libraryTitle] when null.
  final String? title;
  final VoidCallback? onFilterSort;
  final List<M3EMenuNode> overflowMenuEntries;
  final int? pageSize;
  final ValueChanged<int>? onPageSizeChanged;
  final List<int> pageSizeOptions;
  final bool filterSortActive;
  final int filterCount;

  @override
  Widget build(BuildContext context) {
    // 断点取页面视口宽度（已扣除 shell 侧栏），与其他页面的 PageLayoutSpec 保持一致。
    final WindowSizeClass sizeClass = PageLayoutSpec.of(context).sizeClass;

    return PinnedToolbarChrome(
      child: _LibraryPageHeaderToolbar(
        title: title,
        sizeClass: sizeClass,
        onFilterSort: onFilterSort,
        overflowMenuEntries: overflowMenuEntries,
        pageSize: pageSize,
        onPageSizeChanged: onPageSizeChanged,
        pageSizeOptions: pageSizeOptions,
        filterSortActive: filterSortActive,
        filterCount: filterCount,
      ),
    );
  }
}

class _LibraryPageHeaderToolbar extends StatelessWidget {
  const _LibraryPageHeaderToolbar({
    required this.title,
    required this.sizeClass,
    this.onFilterSort,
    this.overflowMenuEntries = const <M3EMenuNode>[],
    this.pageSize,
    this.onPageSizeChanged,
    this.pageSizeOptions = kLibraryPageSizeOptions,
    this.filterSortActive = false,
    this.filterCount = 0,
  });

  /// Defaults to [AppLocalizations.libraryTitle] when null.
  final String? title;
  final WindowSizeClass sizeClass;
  final VoidCallback? onFilterSort;
  final List<M3EMenuNode> overflowMenuEntries;
  final int? pageSize;
  final ValueChanged<int>? onPageSizeChanged;
  final List<int> pageSizeOptions;
  final bool filterSortActive;
  final int filterCount;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final Widget leading = PageTitle(title ?? l10n.libraryTitle);

    final Widget actions = _LibraryHeaderActions(
      sizeClass: sizeClass,
      filterSortActive: filterSortActive,
      filterCount: filterCount,
      onFilterSort: onFilterSort,
      overflowMenuEntries: overflowMenuEntries,
      pageSize: pageSize,
      onPageSizeChanged: onPageSizeChanged,
      pageSizeOptions: pageSizeOptions,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: leading),
        ),
        actions,
      ],
    );
  }
}

class _LibraryHeaderActions extends StatelessWidget {
  const _LibraryHeaderActions({
    required this.sizeClass,
    required this.filterSortActive,
    required this.filterCount,
    this.onFilterSort,
    this.overflowMenuEntries = const <M3EMenuNode>[],
    this.pageSize,
    this.onPageSizeChanged,
    this.pageSizeOptions = kLibraryPageSizeOptions,
  });

  final WindowSizeClass sizeClass;
  final bool filterSortActive;
  final int filterCount;
  final VoidCallback? onFilterSort;
  final List<M3EMenuNode> overflowMenuEntries;
  final int? pageSize;
  final ValueChanged<int>? onPageSizeChanged;
  final List<int> pageSizeOptions;

  List<M3EMenuNode> _menuChildren(AppLocalizations l10n) {
    final List<M3EMenuNode> nodes = List<M3EMenuNode>.of(overflowMenuEntries);
    if (onPageSizeChanged != null && pageSize != null) {
      nodes.add(
        M3EMenuSubmenu(
          label: l10n.libraryPageSizeTooltip,
          leading: Icon(
            Icons.view_module_outlined,
            size: LibraryPageHeaderMetrics.actionIconSize,
          ),
          children: <M3EMenuNode>[
            for (final int option in pageSizeOptions)
              M3EMenuSelectable(
                label: '$option',
                value: option,
                selected: option == pageSize,
                onPressed: () => onPageSizeChanged!(option),
              ),
          ],
        ),
      );
    }
    return nodes;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final double gap = LibraryPageHeaderMetrics.actionSpacing(sizeClass);
    final Color filterColor = filterSortActive
        ? scheme.primary
        : scheme.onSurfaceVariant;
    final List<M3EMenuNode> menuChildren = _menuChildren(l10n);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _HeaderActionIcon(
          icon: Icons.filter_list,
          tooltip: l10n.libraryFilterSortTooltip,
          semanticLabel: filterCount == 0
              ? l10n.libraryFilterSortSemantic
              : '${l10n.libraryFilterCount(filterCount)} · ${l10n.libraryFilterSortSemantic}',
          count: filterCount,
          color: filterColor,
          onPressed: onFilterSort,
        ),
        SizedBox(width: gap),
        if (menuChildren.isEmpty)
          _HeaderActionIcon(
            icon: Icons.more_vert,
            tooltip: l10n.metadataMoreActions,
            onPressed: null,
          )
        else
          AnchoredMenu(
            position: M3EMenuAnchorPosition.bottomEnd,
            children: menuChildren,
            anchorBuilder: (BuildContext context, VoidCallback open) {
              return _HeaderActionIcon(
                icon: Icons.more_vert,
                tooltip: l10n.metadataMoreActions,
                onPressed: open,
              );
            },
          ),
      ],
    );
  }
}

class _HeaderActionIcon extends StatelessWidget {
  const _HeaderActionIcon({
    required this.icon,
    required this.tooltip,
    this.semanticLabel,
    this.count = 0,
    this.color,
    this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final String? semanticLabel;
  final int count;
  final Color? color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final String label = semanticLabel ?? tooltip;
    // M3ETooltip has no hover wait; use Material Tooltip so desktop hover
    // waits [kIconTooltipWait]. Keep [semanticLabel] for a11y (exclude
    // Tooltip semantics to avoid duplicate announcements).
    return Tooltip(
      message: tooltip,
      waitDuration: kIconTooltipWait,
      excludeFromSemantics: true,
      child: M3EIconButton(
        icon: Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: Icon(
            icon,
            size: LibraryPageHeaderMetrics.actionIconSize,
            color: color,
          ),
        ),
        variant: M3EIconButtonVariant.standard,
        size: M3EIconButtonSize.sm,
        semanticLabel: label,
        onPressed: onPressed,
      ),
    );
  }
}
