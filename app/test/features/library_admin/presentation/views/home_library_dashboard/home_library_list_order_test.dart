import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/library_admin/presentation/views/home_library_dashboard/patterns/home_library_list_order.dart';

LocalLibrary _lib(String id, {String catalogKind = 'comic'}) => (
  libraryId: id,
  kind: 'local',
  catalogKind: catalogKind,
  rootPath: '/$id',
  name: id,
  enabledResourceFormatCategories: const <ResourceFormatCategory>[],
  username: '',
  allowHttp: false,
  scanOnStartup: false,
  scanInterval: ScanInterval.disabled,
  pinned: false,
  sidebarOrder: 0,
);

void main() {
  test('applyHomeLibraryListReorder moves item down', () {
    final List<String> items = <String>['a', 'b', 'c', 'd'];
    final List<String> next = applyHomeLibraryListReorder(items, 0, 3);
    expect(next, <String>['b', 'c', 'a', 'd']);
  });

  test('applyHomeLibraryListReorder moves item up', () {
    final List<String> items = <String>['a', 'b', 'c', 'd'];
    final List<String> next = applyHomeLibraryListReorder(items, 3, 0);
    expect(next, <String>['d', 'a', 'b', 'c']);
  });

  test('applyHomeLibraryListReorder ignores invalid indices', () {
    final List<String> items = <String>['a', 'b'];
    expect(applyHomeLibraryListReorder(items, -1, 1), <String>['a', 'b']);
  });

  test(
    'applyHomeLibraryListReorderKeepingImageSets reorders comics and appends image sets',
    () {
      final List<LocalLibrary> full = <LocalLibrary>[
        _lib('c1'),
        _lib('img', catalogKind: 'image_set'),
        _lib('c2'),
      ];
      // Visible order is [c1, c2]; move c1 after c2 (oldIndex 0 → newIndex 2).
      final List<LocalLibrary> next = applyHomeLibraryListReorderKeepingImageSets(
        full,
        0,
        2,
      );
      expect(
        next.map((LocalLibrary library) => library.libraryId).toList(),
        <String>['c2', 'c1', 'img'],
      );
    },
  );
}
