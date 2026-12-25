import 'package:flutter/material.dart';

import 'expressive_segmented_bar_metrics.dart';
import '../../motion/spring_positioned.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// One mutually exclusive segment in [ExpressiveSegmentedBar].
class ExpressiveSegmentedSegment {
  const ExpressiveSegmentedSegment({required this.label, this.semanticLabel});

  final String label;
  final String? semanticLabel;
}

/// M3E-aligned horizontal **segmented control**: spaced text pills with a single
/// sliding selection block ([SpringPositioned]).
///
/// Segment hover/press uses [M3ETappable] + [M3EStateOpacity] only — no
/// press-corner morph (that stays on SplitList rows; do not copy morph here).
class ExpressiveSegmentedBar extends StatefulWidget {
  const ExpressiveSegmentedBar({
    super.key,
    required this.segments,
    required this.selectedIndex,
    required this.onSelected,
  }) : assert(segments.length > 0),
       assert(selectedIndex >= 0 && selectedIndex < segments.length);

  final List<ExpressiveSegmentedSegment> segments;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<ExpressiveSegmentedBar> createState() => _ExpressiveSegmentedBarState();
}

class _ExpressiveSegmentedBarState extends State<ExpressiveSegmentedBar> {
  final GlobalKey _stackKey = GlobalKey();
  late List<GlobalKey> _segmentKeys;

  double _indicatorLeft = 0;
  double _indicatorWidth = 0;

  @override
  void initState() {
    super.initState();
    _segmentKeys = _keysForLength(widget.segments.length);
    WidgetsBinding.instance.addPostFrameCallback(_measureIndicator);
  }

  @override
  void didUpdateWidget(covariant ExpressiveSegmentedBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.segments.length != widget.segments.length) {
      _segmentKeys = _keysForLength(widget.segments.length);
    }
    if (oldWidget.selectedIndex != widget.selectedIndex ||
        oldWidget.segments.length != widget.segments.length) {
      WidgetsBinding.instance.addPostFrameCallback(_measureIndicator);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback(_measureIndicator);
  }

  List<GlobalKey> _keysForLength(int length) {
    return List<GlobalKey>.generate(length, (_) => GlobalKey());
  }

  void _measureIndicator(Duration _) {
    if (!mounted) {
      return;
    }
    final RenderBox? stackBox =
        _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final BuildContext? segmentContext =
        _segmentKeys[widget.selectedIndex].currentContext;
    final RenderBox? segmentBox =
        segmentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || segmentBox == null || !segmentBox.hasSize) {
      return;
    }
    final Offset topLeft = segmentBox.localToGlobal(
      Offset.zero,
      ancestor: stackBox,
    );
    final double left = topLeft.dx;
    final double width = segmentBox.size.width;
    if (left == _indicatorLeft && width == _indicatorWidth) {
      return;
    }
    setState(() {
      _indicatorLeft = left;
      _indicatorWidth = width;
    });
  }

  void _handleSegmentTap(int index) {
    if (index == widget.selectedIndex) {
      return;
    }
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final M3ETypeScale type = theme.typeScale;

    final double barHeight =
        (MediaQuery.textScalerOf(context).scale(14) *
                    (type.labelLarge.height ?? 1.4) +
                16)
            .clamp(48, double.infinity);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        height: barHeight,
        child: Stack(
          key: _stackKey,
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: <Widget>[
            if (_indicatorWidth > 0)
              SpringPositioned(
                rect: Rect.fromLTWH(
                  _indicatorLeft,
                  0,
                  _indicatorWidth,
                  barHeight,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(
                      ExpressiveSegmentedBarMetrics.pillBorderRadius(barHeight),
                    ),
                  ),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (int i = 0; i < widget.segments.length; i++)
                  Padding(
                    padding: EdgeInsets.only(
                      right: i < widget.segments.length - 1
                          ? ExpressiveSegmentedBarMetrics.segmentGap
                          : 0,
                    ),
                    child: _SegmentTapTarget(
                      key: _segmentKeys[i],
                      height: barHeight,
                      selected: i == widget.selectedIndex,
                      label: widget.segments[i].label,
                      semanticLabel:
                          widget.segments[i].semanticLabel ??
                          widget.segments[i].label,
                      selectedStyle: type.labelLarge.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSecondaryContainer,
                      ),
                      unselectedStyle: type.labelLarge.copyWith(
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                      onTap: () => _handleSegmentTap(i),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentTapTarget extends StatelessWidget {
  const _SegmentTapTarget({
    super.key,
    required this.height,
    required this.selected,
    required this.label,
    required this.semanticLabel,
    required this.selectedStyle,
    required this.unselectedStyle,
    required this.onTap,
  });

  final double height;
  final bool selected;
  final String label;
  final String semanticLabel;
  final TextStyle selectedStyle;
  final TextStyle unselectedStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final Color stateRole = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      child: M3ETappable(
        onTap: onTap,
        excludeSemantics: true,
        builder: (BuildContext context, M3EInteractionState state) {
          final double alpha = state.opacity;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: alpha > 0
                  ? stateRole.withValues(alpha: alpha)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(
                ExpressiveSegmentedBarMetrics.pillBorderRadius(height),
              ),
            ),
            child: M3EFocusRing(
              focused: state.focused,
              radius: BorderRadius.circular(height / 2),
              child: SizedBox(
                height: height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal:
                        ExpressiveSegmentedBarMetrics.segmentHorizontalPadding,
                  ),
                  child: Center(
                    child: Text(
                      label,
                      maxLines: 1,
                      style: selected ? selectedStyle : unselectedStyle,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
