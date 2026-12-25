import 'package:flutter/widgets.dart';
import 'package:eromi/features/reader/presentation/view_models/reader_view_model.dart';

/// The active viewport lifetime survives page turns, but ends on Reader exit.
class ReaderPageMenuScope extends InheritedWidget {
  const ReaderPageMenuScope({
    super.key,
    required this.viewKey,
    required super.child,
  });

  final ReaderViewModelKey viewKey;

  @override
  bool updateShouldNotify(ReaderPageMenuScope oldWidget) =>
      oldWidget.viewKey != viewKey;
}
