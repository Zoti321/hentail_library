import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/platform_desktop.dart';

/// A page-local find command, considered only after descendant shortcuts.
/// Hidden pages, modal routes and active IME composition retain their focus.
class PageSearchShortcut extends StatefulWidget {
  const PageSearchShortcut({
    super.key,
    required this.focusNode,
    required this.child,
  });

  final FocusNode focusNode;
  final Widget child;

  @override
  State<PageSearchShortcut> createState() => _PageSearchShortcutState();
}

class _PageSearchShortcutState extends State<PageSearchShortcut> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addLateKeyEventHandler(_onKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_onKey);
    super.dispose();
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (!isDesktop ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.keyF ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false) {
      return KeyEventResult.ignored;
    }
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final bool macOS = Theme.of(context).platform == TargetPlatform.macOS;
    final bool modifier = macOS
        ? keyboard.isMetaPressed
        : keyboard.isControlPressed;
    if (!modifier ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed ||
        (macOS ? keyboard.isControlPressed : keyboard.isMetaPressed)) {
      return KeyEventResult.ignored;
    }
    final BuildContext? focusedContext =
        FocusManager.instance.primaryFocus?.context;
    final EditableTextState? editor = focusedContext
        ?.findAncestorStateOfType<EditableTextState>();
    final TextRange? composition = editor?.widget.controller.value.composing;
    if (composition != null &&
        composition.isValid &&
        !composition.isCollapsed) {
      return KeyEventResult.ignored;
    }
    widget.focusNode.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
