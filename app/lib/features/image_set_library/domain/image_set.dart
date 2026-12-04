import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_metadata_form.dart';

/// Image set：库内一级子目录或库根图集（GLOSSARY）。
///
/// 元数据草稿编辑态在 [ImageSetMetadataForm]；
/// 应用/差异在本实体（[metadataDiffAgainst]）。Author 等 facets 由调用方传入当前投影。
class ImageSet {
  const ImageSet({
    required this.imageSetId,
    required this.libraryId,
    required this.relativePath,
    required this.name,
    required this.isRoot,
    this.nameLocked = false,
  });

  final String imageSetId;
  final String libraryId;

  /// `/` 分隔的库根相对路径；库根图集为空。
  final String relativePath;

  /// 显示名；同步扫描来源为目录名或压缩包文件名。
  final String name;
  final bool isRoot;

  /// 名称的 Metadata field lock；锁定时同步保留用户名称。
  final bool nameLocked;

  ImageSet copyWith({String? name, bool? nameLocked}) => ImageSet(
    imageSetId: imageSetId,
    libraryId: libraryId,
    relativePath: relativePath,
    name: name ?? this.name,
    isRoot: isRoot,
    nameLocked: nameLocked ?? this.nameLocked,
  );

  /// 相对本实体与当前 facets 的同步差异。
  ///
  /// 名称变化时不单独出 `nameLocked` patch（Core 写名即 lock）。
  ImageSetMetadataDraftDiff metadataDiffAgainst(
    ImageSetMetadataForm draft, {
    required ImageSetFacets currentFacets,
  }) {
    final ImageSetMetadataForm ready = draft.normalized;
    final ImageSetMetadataFormValidation validation = ready.validate();
    if (!validation.isValid) {
      return ImageSetMetadataDraftInvalid(validation);
    }

    final String? namePatch = ready.name != name ? ready.name : null;
    final bool? nameLockedPatch =
        namePatch == null && ready.nameLocked != nameLocked
        ? ready.nameLocked
        : null;
    final List<String>? authorsPatch =
        !_sameOrderedStrings(ready.authors, currentFacets.authors)
        ? List<String>.of(ready.authors)
        : null;

    if (namePatch == null && nameLockedPatch == null && authorsPatch == null) {
      return const ImageSetMetadataDraftUnchanged();
    }
    return ImageSetMetadataDraftChanges(
      updated: namePatch == null && nameLockedPatch == null
          ? this
          : copyWith(
              name: namePatch,
              nameLocked: namePatch != null ? true : nameLockedPatch,
            ),
      name: namePatch,
      nameLocked: nameLockedPatch,
      authors: authorsPatch,
    );
  }
}

bool _sameOrderedStrings(List<String> a, List<String> b) {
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
