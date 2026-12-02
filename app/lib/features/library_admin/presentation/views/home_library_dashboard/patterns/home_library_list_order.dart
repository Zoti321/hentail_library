import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';

/// 首页库列表顺序变换（纯函数；UI 只负责触发索引，持久化由上层处理）。
List<T> applyHomeLibraryListReorder<T>(
  List<T> items,
  int oldIndex,
  int newIndex,
) => applyReorder<T>(items, oldIndex, newIndex);

/// Reorder only non–Image set libraries (visible rows), then append Image set
/// libraries in their prior relative order so hidden entries stay in the
/// persisted sidebar layout.
List<LocalLibrary> applyHomeLibraryListReorderKeepingImageSets(
  List<LocalLibrary> full,
  int oldIndex,
  int newIndex,
) {
  final List<LocalLibrary> visible = full
      .where((LocalLibrary library) => !isImageSetLibrary(library))
      .toList(growable: false);
  final List<LocalLibrary> imageSets = full
      .where(isImageSetLibrary)
      .toList(growable: false);
  final List<LocalLibrary> reorderedVisible = applyHomeLibraryListReorder(
    visible,
    oldIndex,
    newIndex,
  );
  return <LocalLibrary>[...reorderedVisible, ...imageSets];
}
