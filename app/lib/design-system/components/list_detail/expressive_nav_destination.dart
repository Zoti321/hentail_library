import 'package:flutter/material.dart';

import '../../util/navigation_rail_icon.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// list-detail 左侧导航项（胶囊形），与设置页宽屏 rail 同款视觉。
///
/// - 选中：`secondaryContainer` 底色 + `onSecondaryContainer` 文字/图标。
/// - 未选中：透明底 + `onSurfaceVariant` 文字/图标。
/// - hover / press / focus 由 [M3ETappable] + [M3EStateOpacity] 状态层呈现。
/// - 无 press 圆角 morph（morph 仅 SplitList 行；do not copy）。
class ExpressiveNavDestination extends StatelessWidget {
  const ExpressiveNavDestination({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  static const BorderRadius _capsuleRadius = BorderRadius.all(
    Radius.circular(28),
  );

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final M3ETypeScale type = M3ETheme.of(context).typeScale;
    final Color foreground = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;

    return M3ETappable(
      onTap: onTap,
      semanticLabel: label,
      builder: (BuildContext context, M3EInteractionState state) {
        final double alpha = state.opacity;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : Colors.transparent,
            borderRadius: _capsuleRadius,
          ),
          child: ClipRRect(
            borderRadius: _capsuleRadius,
            child: Stack(
              fit: StackFit.passthrough,
              children: <Widget>[
                SizedBox(
                  height: 56,
                  child: Row(
                    children: <Widget>[
                      const SizedBox(width: 16),
                      if (icon != null) ...<Widget>[
                        NavigationRailIcon(
                          icon: icon!,
                          selected: selected,
                          size: 24,
                          color: foreground,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          label,
                          style: type.labelLarge.copyWith(color: foreground),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
                if (alpha > 0)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ColoredBox(
                        color: foreground.withValues(alpha: alpha),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
