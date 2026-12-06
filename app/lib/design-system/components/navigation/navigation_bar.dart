import 'package:flutter/material.dart';

import 'navigation_rail.dart';
import '../../util/navigation_rail_icon.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// MD3E shell bottom navigation ([M3ENavigationBar]) for medium- viewports.
class ExpressiveNavigationBar extends StatelessWidget {
  const ExpressiveNavigationBar({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.backgroundColor,
  });

  final List<ExpressiveNavigationRailDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    if (destinations.isEmpty) {
      return const SizedBox.shrink();
    }
    // M3ENavigationBar clamps negative indices to 0 (Home). Keep true
    // empty selection for routes like `/media` / `/history` (ADR-0070).
    if (selectedIndex < 0) {
      return _UnselectedNavigationBar(
        destinations: destinations,
        onDestinationSelected: onDestinationSelected,
        backgroundColor: backgroundColor,
      );
    }

    final int resolvedIndex = selectedIndex.clamp(0, destinations.length - 1);

    return M3ENavigationBar(
      destinations: <M3ENavigationBarDestination>[
        for (final ExpressiveNavigationRailDestination destination
            in destinations)
          M3ENavigationBarDestination(
            icon: NavigationRailIcon(
              icon: destination.icon,
              selectedIcon: destination.selectedIcon,
              selected: false,
            ),
            selectedIcon: NavigationRailIcon(
              icon: destination.icon,
              selectedIcon: destination.selectedIcon,
              selected: true,
            ),
            label: destination.label,
          ),
      ],
      selectedIndex: resolvedIndex,
      onDestinationSelected: onDestinationSelected,
      backgroundColor: backgroundColor,
      size: M3ENavBarSize.small,
      labelBehavior: M3ENavBarLabelBehavior.alwaysShow,
    );
  }
}

class _UnselectedNavigationBar extends StatelessWidget {
  const _UnselectedNavigationBar({
    required this.destinations,
    required this.onDestinationSelected,
    this.backgroundColor,
  });

  final List<ExpressiveNavigationRailDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color foreground = scheme.onSurfaceVariant;
    return Material(
      color: backgroundColor ?? scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < destinations.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onDestinationSelected(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        NavigationRailIcon(
                          icon: destinations[i].icon,
                          selectedIcon: destinations[i].selectedIcon,
                          selected: false,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          destinations[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typeScale.labelMedium.copyWith(
                            color: foreground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
