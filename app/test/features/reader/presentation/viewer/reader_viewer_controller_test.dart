import 'package:hentai_library/features/reader/presentation/viewer/reader_viewer_controller.dart';
import 'package:test/test.dart';

void main() {
  group('ReaderViewerController', () {
    test('moveToPage invokes attached callback', () {
      final ReaderViewerController controller = ReaderViewerController();
      final List<int> pages = <int>[];
      controller.attach(pages.add);

      controller.moveToPage(5);
      controller.moveToPage(12);

      expect(pages, <int>[5, 12]);
    });

    test('moveToPage after detach is a no-op', () {
      final ReaderViewerController controller = ReaderViewerController();
      final List<int> pages = <int>[];
      controller.attach(pages.add);
      controller.detach();

      controller.moveToPage(3);

      expect(pages, isEmpty);
    });

    test('reattach replaces previous callback', () {
      final ReaderViewerController controller = ReaderViewerController();
      final List<int> first = <int>[];
      final List<int> second = <int>[];
      controller.attach(first.add);
      controller.attach(second.add);

      controller.moveToPage(9);

      expect(first, isEmpty);
      expect(second, <int>[9]);
    });
  });
}
