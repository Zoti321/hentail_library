import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/library_form.dart';

/// Library 投影相对规范化草稿的同步差异（编辑路径；创建无原实体）。
///
/// 调用方先 [LibraryForm.validate]；本 diff **不**重做字段校验。
sealed class LibraryFormDraftDiff {
  const LibraryFormDraftDiff();
}

final class LibraryFormDraftUnchanged extends LibraryFormDraftDiff {
  const LibraryFormDraftUnchanged();
}

final class LibraryFormDraftChanges extends LibraryFormDraftDiff {
  const LibraryFormDraftChanges({
    required this.rootChanged,
    required this.settingsChanged,
    required this.remoteConnectionChanged,
  });

  final bool rootChanged;
  final bool settingsChanged;
  final bool remoteConnectionChanged;
}

extension LocalLibraryFormDiff on LocalLibrary {
  /// 相对已规范化草稿的差异；名称/扫描/格式组计入 [LibraryFormDraftChanges.settingsChanged]。
  LibraryFormDraftDiff formDiffAgainst(LibraryForm ready) {
    final bool rootChanged = ready.rootPath != rootPath.trim();
    final bool settingsChanged = settingsDifferFromForm(ready);
    final bool remoteConnectionChanged =
        ready.isRemote &&
        (ready.rootPath != rootPath.trim() ||
            ready.username != username.trim() ||
            ready.allowHttp != allowHttp ||
            ready.password.isNotEmpty);

    if (!rootChanged && !settingsChanged && !remoteConnectionChanged) {
      return const LibraryFormDraftUnchanged();
    }
    return LibraryFormDraftChanges(
      rootChanged: rootChanged,
      settingsChanged: settingsChanged,
      remoteConnectionChanged: remoteConnectionChanged,
    );
  }

  /// 名称、扫描与资源格式组是否相对草稿变化（创建后补写设置也走此比较）。
  bool settingsDifferFromForm(LibraryForm ready) {
    return ready.name != name.trim() ||
        ready.scanOnStartup != scanOnStartup ||
        ready.scanInterval != scanInterval ||
        !_sameOrderedGroups(
          ready.enabledResourceFormatCategories,
          enabledResourceFormatCategories,
        );
  }
}

bool _sameOrderedGroups(
  List<ResourceFormatCategory> a,
  List<ResourceFormatCategory> b,
) {
  if (a.length != b.length) {
    return false;
  }
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
