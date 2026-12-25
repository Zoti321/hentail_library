import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/features/reading_history/presentation/patterns/history/history_time_grouping.dart';
import 'package:eromi/features/reading_history/presentation/patterns/history/reading_history_list_layout.dart';
import 'package:eromi/features/reading_history/presentation/widgets/spring_expand_panel.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 五档时间分组 + 可折叠组标题（sliver）+ 组内卡片网格。
class ReadingHistoryGroupedList<T> extends StatefulWidget {
  const ReadingHistoryGroupedList({
    super.key,
    required this.groups,
    required this.itemBuilder,
  });

  final List<HistoryTimeGroup<T>> groups;
  final Widget Function(BuildContext context, T item) itemBuilder;

  @override
  State<ReadingHistoryGroupedList<T>> createState() =>
      _ReadingHistoryGroupedListState<T>();
}

class _ReadingHistoryGroupedListState<T>
    extends State<ReadingHistoryGroupedList<T>> {
  /// Empty buckets start collapsed; non-empty start expanded (absent = expanded).
  final Set<HistoryTimeSection> _collapsed = <HistoryTimeSection>{};
  final Set<HistoryTimeSection> _expandedOverride = <HistoryTimeSection>{};
  bool _seededEmptyCollapse = false;

  @override
  void didUpdateWidget(ReadingHistoryGroupedList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.groups, widget.groups)) {
      _seedEmptyCollapsedDefaults();
    }
  }

  @override
  void initState() {
    super.initState();
    _seedEmptyCollapsedDefaults();
  }

  void _seedEmptyCollapsedDefaults() {
    for (final HistoryTimeGroup<T> group in widget.groups) {
      if (group.items.isEmpty && !_expandedOverride.contains(group.section)) {
        _collapsed.add(group.section);
      }
    }
    _seededEmptyCollapse = true;
  }

  bool _isExpanded(HistoryTimeGroup<T> group) {
    if (!_seededEmptyCollapse) {
      _seedEmptyCollapsedDefaults();
    }
    return !_collapsed.contains(group.section);
  }

  void _toggle(HistoryTimeSection section) {
    setState(() {
      if (_collapsed.contains(section)) {
        _collapsed.remove(section);
        _expandedOverride.add(section);
      } else {
        _collapsed.add(section);
        _expandedOverride.remove(section);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final M3ESpacing spacing = M3ETheme.of(context).spacing;

    return SliverMainAxisGroup(
      slivers: <Widget>[
        for (int index = 0; index < widget.groups.length; index++) ...<Widget>[
          if (index > 0)
            SliverToBoxAdapter(child: SizedBox(height: spacing.md)),
          _HistoryGroupSection<T>(
            group: widget.groups[index],
            expanded: _isExpanded(widget.groups[index]),
            onHeaderPressed: () => _toggle(widget.groups[index].section),
            itemBuilder: widget.itemBuilder,
          ),
        ],
      ],
    );
  }
}

class _HistoryGroupSection<T> extends StatelessWidget {
  const _HistoryGroupSection({
    required this.group,
    required this.expanded,
    required this.onHeaderPressed,
    required this.itemBuilder,
  });

  final HistoryTimeGroup<T> group;
  final bool expanded;
  final VoidCallback onHeaderPressed;
  final Widget Function(BuildContext context, T item) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final M3ESpacing spacing = M3ETheme.of(context).spacing;

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: _HistorySectionHeader(
            section: group.section,
            itemCount: group.totalCount,
            expanded: expanded,
            onPressed: onHeaderPressed,
          ),
        ),
        SliverToBoxAdapter(
          child: SpringExpandPanel(
            expanded: expanded,
            child: Padding(
              padding: EdgeInsets.only(top: spacing.xs),
              child: group.items.isEmpty
                  ? const SizedBox.shrink()
                  : ReadingHistoryListGrid(
                      itemCount: group.items.length,
                      itemBuilder: (BuildContext context, int index) {
                        return itemBuilder(context, group.items[index]);
                      },
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HistorySectionHeader extends StatelessWidget {
  const _HistorySectionHeader({
    required this.section,
    required this.itemCount,
    required this.expanded,
    required this.onPressed,
  });

  final HistoryTimeSection section;
  final int itemCount;
  final bool expanded;
  final VoidCallback onPressed;

  static const String _separator = ' • ';

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final M3ETypeScale type = theme.typeScale;
    final String bucketLabel = historyTimeSectionLabel(l10n, section);
    final String countLabel = l10n.historySectionItemCount(itemCount);
    final String titleText = '$bucketLabel$_separator$countLabel';

    return Semantics(
      button: true,
      expanded: expanded,
      label: '$bucketLabel，$countLabel',
      child: M3ETappable(
        onTap: onPressed,
        trackHover: true,
        semanticLabel: null,
        builder: (BuildContext context, M3EInteractionState state) {
          final Color foreground = scheme.onSurface;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: state.hovered || state.focused
                  ? scheme.surfaceContainerHigh
                  : scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: state.focused
                  ? Border.fromBorderSide(
                      BorderSide(color: scheme.primary, width: 2),
                    )
                  : null,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: theme.spacing.md,
                  vertical: theme.spacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        titleText,
                        style: type.labelLarge.copyWith(
                          fontWeight: FontWeight.w600,
                          color: foreground,
                        ),
                      ),
                    ),
                    SpringValue(
                      value: expanded ? 0.5 : 0,
                      builder:
                          (BuildContext context, double turns, Widget? child) {
                            return Transform.rotate(
                              angle: turns * 2 * math.pi,
                              child: child,
                            );
                          },
                      child: Icon(
                        Symbols.expand_more,
                        size: 24,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
