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

  Widget _icon(
    ExpressiveNavigationRailDestination destination,
    int index,
    bool selected,
  ) => Builder(
    builder: (context) {
      final FocusNode? node = context
          .findAncestorWidgetOfExactType<M3ETappable>()
          ?.focusNode;
      if (node != null) {
        _destinationFocus[index] = node;
      }
      return NavigationRailIcon(
        icon: destination.icon,
        selectedIcon: destination.selectedIcon,
        selected: selected,
      );
    },
  );

  Widget _menu(BuildContext context) => AppIconButton(
    focusNode: _menuFocus,
    variant: M3EIconButtonVariant.standard,
    icon: Icon(_extended ? M3EIcons.menu_open : M3EIcons.menu),
    tooltip: _extended
        ? DesignSystemLocalizations.of(context).collapseNavigationTooltip
        : DesignSystemLocalizations.of(context).expandNavigationTooltip,
    onPressed: () => _setExpanded(!_extended),
  );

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
      onDismissModal: () {
        _setExpanded(false);
        widget.onDismissModal?.call();
      },
      expandedWidth: ExpressiveNavigationRailMetrics.expandedWidth,
      selectedIndex: widget.selectedIndex,
      onDestinationSelected: widget.onDestinationSelected,
      leading: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: _showPeek ? const SizedBox(height: 48) : _menu(context),
        ),
      ),
      sections: <M3ENavigationRailSection>[
        M3ENavigationRailSection(
          destinations: <M3ENavigationRailDestination>[
            for (int i = 0; i < widget.destinations.length; i++)
              M3ENavigationRailDestination(
                icon: _icon(widget.destinations[i], i, false),
                selectedIcon: _icon(widget.destinations[i], i, true),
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
            child: _menu(context),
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
