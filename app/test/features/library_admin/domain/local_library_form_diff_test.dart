import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/local_library_form_diff.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/library_form.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:test/test.dart';

LocalLibrary _lib({
  String kind = 'local',
  String catalogKind = 'comic',
  String root = '/r',
  String name = 'A',
  String username = '',
  bool allowHttp = false,
  List<ResourceFormatCategory>? groups,
  bool scanOnStartup = false,
  ScanInterval scanInterval = ScanInterval.disabled,
}) {
  return (
    libraryId: 'lib-1',
    kind: kind,
    catalogKind: catalogKind,
    rootPath: root,
    name: name,
    enabledResourceFormatCategories:
        groups ??
        (kind == 'remote'
            ? <ResourceFormatCategory>[
                ResourceFormatCategory.pdf,
                ResourceFormatCategory.epub,
                ResourceFormatCategory.archive,
              ]
            : ResourceFormatCategory.all),
    username: username,
    allowHttp: allowHttp,
    scanOnStartup: scanOnStartup,
    scanInterval: scanInterval,
    pinned: false,
    sidebarOrder: 0,
  );
}

void main() {
  group('LocalLibrary.formDiffAgainst', () {
    test('unchanged when normalized draft matches', () {
      final LocalLibrary original = _lib();
      expect(
        original.formDiffAgainst(
          LibraryForm.fromLibrary(original).normalizedForEdit(original),
        ),
        isA<LibraryFormDraftUnchanged>(),
      );
    });

    test('local root and settings changes are flagged separately', () {
      final LocalLibrary original = _lib(root: '/old', name: 'A');
      final LibraryFormDraftChanges diff =
          original.formDiffAgainst(
                LibraryForm.fromLibrary(original)
                    .copyWith(rootPath: '/new', name: 'B', scanOnStartup: true)
                    .normalizedForEdit(original),
              )
              as LibraryFormDraftChanges;
      expect(diff.rootChanged, isTrue);
      expect(diff.settingsChanged, isTrue);
      expect(diff.remoteConnectionChanged, isFalse);
    });

    test('remote password marks connection change without settings', () {
      final LocalLibrary original = _lib(
        kind: 'remote',
        root: 'https://a.example/dav',
        name: 'Nas',
        username: 'u',
      );
      final LibraryFormDraftChanges diff =
          original.formDiffAgainst(
                LibraryForm.fromLibrary(
                  original,
                ).copyWith(password: 'secret').normalizedForEdit(original),
              )
              as LibraryFormDraftChanges;
      expect(diff.remoteConnectionChanged, isTrue);
      expect(diff.settingsChanged, isFalse);
      expect(diff.rootChanged, isFalse);
    });
  });
}
