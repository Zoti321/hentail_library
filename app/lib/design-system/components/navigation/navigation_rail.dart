import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../actions/app_icon_button.dart';
import '../../l10n/design_system_localizations.dart';
import '../../util/navigation_rail_icon.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// Layout metrics from Figma `ExpressiveNavigationRail` `41:1577` (MASTER §5.6).
abstract final class ExpressiveNavigationRailMetrics {
  static const double collapsedWidth = 80;
  static const double expandedWidth = 256;
}

/// One primary shell destination (home / library / manage / history / settings).
class ExpressiveNavigationRailDestination {
  const ExpressiveNavigationRailDestination({
    required this.label,
    required this.icon,
    IconData? selectedIcon,
  }) : selectedIcon = selectedIcon ?? icon;

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// MD3E shell navigation rail ([M3ENavigationRail] + lab theme overrides).
class ExpressiveNavigationRail extends StatefulWidget {
  const ExpressiveNavigationRail({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.extended,
    required this.onDestinationSelected,
    this.onMenuPressed,
    this.modality = M3ENavigationRailModality.standard,
    this.hideWhenCollapsed = false,
    this.onDismissModal,
    this.controller,
  });

  final List<ExpressiveNavigationRailDestination> destinations;
  final int selectedIndex;
  final bool extended;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback? onMenuPressed;
  final M3ENavigationRailModality modality;
  final bool hideWhenCollapsed;
  final VoidCallback? onDismissModal;
  final M3ENavigationRailController? controller;

  @override
  State<ExpressiveNavigationRail> createState() =>
      _ExpressiveNavigationRailState();
}

class _ExpressiveNavigationRailState extends State<ExpressiveNavigationRail> {
  final FocusNode _menuFocus = FocusNode(debugLabel: 'navigation menu');
  final Map<int, FocusNode> _destinationFocus = <int, FocusNode>{};
  final OverlayPortalController _peek = OverlayPortalController();
  final LayerLink _anchor = LayerLink();
  late bool _extended;
  M3ENavigationRailController? _bound;
  late final ValueChanged<int> _selectCallback = _select;

  bool get _showPeek =>
      widget.hideWhenCollapsed &&
      !_extended &&
      widget.modality != M3ENavigationRailModality.modal;

  @override
  void initState() {
    super.initState();
    _extended = widget.extended;
    _bindController();
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
  }

  @override
  void didUpdateWidget(covariant ExpressiveNavigationRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.extended != widget.extended) {
      _extended = widget.extended;
    }
    if (oldWidget.controller != widget.controller) {
      _bindController();
    } else {
      _bound?.updateIndex(widget.selectedIndex);
      _bound?.updateExpanded(expanded: _extended);
    }
    _destinationFocus.removeWhere(
      (index, _) => index >= widget.destinations.length,
    );
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    _bound?.removeListener(_onController);
    _bound?.detach(_selectCallback);
    _menuFocus.dispose();
    super.dispose();
  }

  void _bindController() {
    _bound?.removeListener(_onController);
    _bound?.detach(_selectCallback);
    _bound = widget.controller;
    _bound?.attach(
      select: _selectCallback,
      setExpanded: _setExpanded,
      setVisible: _setExpanded,
      index: widget.selectedIndex,
      expanded: _extended,
      visible: !_showPeek,
    );
    _bound?.addListener(_onController);
  }

  void _select(int index) => widget.onDestinationSelected(index);

  void _onController() {
    final M3ENavigationRailController? controller = _bound;
    if (controller == null) {
      return;
    }
    if (controller.index != widget.selectedIndex) {
      _select(controller.index);
    }
    if (controller.expanded != _extended) {
      _setExpanded(controller.expanded);
    }
  }

  void _setExpanded(bool value) {
    if (_extended == value) {
      return;
    }
    setState(() => _extended = value);
    _bound?.updateExpanded(expanded: value);
    _bound?.updateVisible(visible: value || !widget.hideWhenCollapsed);
    widget.onMenuPressed?.call();
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final List<FocusNode> nodes = <FocusNode>[
      _menuFocus,
      if (!_showPeek)
        for (int i = 0; i < widget.destinations.length; i++)
          if (_destinationFocus[i] case final FocusNode node) node,
    ];
    final int current = nodes.indexWhere((node) => node.hasFocus);
    if (current < 0) {
      return KeyEventResult.ignored;
    }
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    final int delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowRight => rtl ? -1 : 1,
      LogicalKeyboardKey.arrowLeft => rtl ? 1 : -1,
      _ => 0,
    };
    if (delta == 0) {
      return KeyEventResult.ignored;
    }
    nodes[(current + delta) % nodes.length].requestFocus();
    return KeyEventResult.handled;
  }

  void _recordDestinationFocus(int index, FocusNode node) {
    _destinationFocus[index] = node;
  }

  void _toggleExpanded() => _setExpanded(!_extended);

  void _dismissModal() {
    _setExpanded(false);
    widget.onDismissModal?.call();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (_showPeek) {
        _peek.show();
      } else {
        _peek.hide();
      }
    });
    final Widget rail = M3ENavigationRail(
      type: _extended
          ? M3ENavigationRailType.alwaysExpand
          : M3ENavigationRailType.alwaysCollapse,
      modality: widget.modality,
      hideWhenCollapsed: widget.hideWhenCollapsed,
      onDismissModal: _dismissModal,
      expandedWidth: ExpressiveNavigationRailMetrics.expandedWidth,
      selectedIndex: widget.selectedIndex,
      onDestinationSelected: widget.onDestinationSelected,
      leading: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: _showPeek
              ? const SizedBox(height: 48)
              : _NavigationMenu(
                  focusNode: _menuFocus,
                  expanded: _extended,
                  onPressed: _toggleExpanded,
                ),
        ),
      ),
      sections: <M3ENavigationRailSection>[
        M3ENavigationRailSection(
          destinations: <M3ENavigationRailDestination>[
            for (int i = 0; i < widget.destinations.length; i++)
              M3ENavigationRailDestination(
                icon: _DestinationIcon(
                  destination: widget.destinations[i],
                  index: i,
                  selected: false,
                  onFocusFound: _recordDestinationFocus,
                ),
                selectedIcon: _DestinationIcon(
                  destination: widget.destinations[i],
                  index: i,
                  selected: true,
                  onFocusFound: _recordDestinationFocus,
                ),
                label: widget.destinations[i].label,
              ),
          ],
        ),
      ],
    );
    return OverlayPortal(
      overlayLocation: OverlayChildLocation.rootOverlay,
      controller: _peek,
      overlayChildBuilder: (context) => Positioned(
        left: 0,
        top: 0,
        child: CompositedTransformFollower(
          link: _anchor,
          showWhenUnlinked: false,
          offset: Offset(8, M3ETheme.of(context).navigationRailTheme.topSpace),
          child: Material(
            type: MaterialType.transparency,
            child: _NavigationMenu(
              focusNode: _menuFocus,
              expanded: _extended,
              onPressed: _toggleExpanded,
            ),
          ),
        ),
      ),
      child: CompositedTransformTarget(
        link: _anchor,
        child: ExcludeFocus(excluding: _showPeek, child: rail),
      ),
    );
  }
}

class _NavigationMenu extends StatelessWidget {
  const _NavigationMenu({
    required this.focusNode,
    required this.expanded,
    required this.onPressed,
  });
  final FocusNode focusNode;
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => AppIconButton(
    focusNode: focusNode,
    variant: M3EIconButtonVariant.standard,
    icon: Icon(expanded ? M3EIcons.menu_open : M3EIcons.menu),
    tooltip: expanded
        ? DesignSystemLocalizations.of(context).collapseNavigationTooltip
        : DesignSystemLocalizations.of(context).expandNavigationTooltip,
    onPressed: onPressed,
  );
}

class _DestinationIcon extends StatelessWidget {
  const _DestinationIcon({
    required this.destination,
    required this.index,
    required this.selected,
    required this.onFocusFound,
  });
  final ExpressiveNavigationRailDestination destination;
  final int index;
  final bool selected;
  final void Function(int index, FocusNode node) onFocusFound;

  @override
  Widget build(BuildContext context) {
    final node = context
        .findAncestorWidgetOfExactType<M3ETappable>()
        ?.focusNode;
    if (node != null) {
      onFocusFound(index, node);
    }
    return NavigationRailIcon(
      icon: destination.icon,
      selectedIcon: destination.selectedIcon,
      selected: selected,
    );
  }
}
