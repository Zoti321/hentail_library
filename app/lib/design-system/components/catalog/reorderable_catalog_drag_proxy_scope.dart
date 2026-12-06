import 'package:flutter/widgets.dart';

/// Marks the overlay proxy build of a reorderable catalog item.
class ReorderableCatalogDragProxyScope extends InheritedWidget {
  const ReorderableCatalogDragProxyScope({
    super.key,
    required this.active,
    required super.child,
  });

  final bool active;

  static bool maybeOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<
              ReorderableCatalogDragProxyScope
            >()
            ?.active ??
        false;
  }

  @override
  bool updateShouldNotify(ReorderableCatalogDragProxyScope oldWidget) {
    return active != oldWidget.active;
  }
}
