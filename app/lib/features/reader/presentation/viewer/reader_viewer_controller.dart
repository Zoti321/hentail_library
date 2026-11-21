import 'package:flutter/foundation.dart';

/// Command surface for Mihon-style `moveToPage` after mode/layout changes.
///
/// Viewers register their align callback; the shell/session notifier calls
/// [moveToPage] with a 1-based absolute page index.
class ReaderViewerController extends ChangeNotifier {
  void Function(int pageOneBased)? _moveToPage;

  void attach(void Function(int pageOneBased) moveToPage) {
    _moveToPage = moveToPage;
  }

  void detach() {
    _moveToPage = null;
  }

  void moveToPage(int pageOneBased) {
    _moveToPage?.call(pageOneBased);
  }
}
