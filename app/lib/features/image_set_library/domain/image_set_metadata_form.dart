import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';

/// Image set 元数据编辑草稿（名称 / 名称锁 / Author）。
///
/// 语义迁移（与实体求差异）在 [ImageSet.metadataDiffAgainst]；
/// 本类型只保留草稿编辑操作、字段级 [validate] 与 [normalized]。
final class ImageSetMetadataForm {
  const ImageSetMetadataForm({
    required this.name,
    required this.nameLocked,
    required this.authors,
  });

  factory ImageSetMetadataForm.from({
    required ImageSet imageSet,
    required ImageSetFacets facets,
  }) {
    return ImageSetMetadataForm(
      name: imageSet.name,
      nameLocked: imageSet.nameLocked,
      authors: List<String>.of(facets.authors),
    );
  }

  final String name;
  final bool nameLocked;
  final List<String> authors;

  ImageSetMetadataForm copyWith({
    String? name,
    bool? nameLocked,
    List<String>? authors,
  }) {
    return ImageSetMetadataForm(
      name: name ?? this.name,
      nameLocked: nameLocked ?? this.nameLocked,
      authors: authors ?? this.authors,
    );
  }

  ImageSetMetadataForm get normalized {
    return ImageSetMetadataForm(
      name: name.trim(),
      nameLocked: nameLocked,
      authors: List<String>.of(authors),
    );
  }

  ImageSetMetadataFormValidation validate() {
    final ImageSetMetadataForm ready = normalized;
    return ImageSetMetadataFormValidation(
      nameError: ready.name.isEmpty ? '图集名称不能为空' : null,
    );
  }
}

final class ImageSetMetadataFormValidation {
  const ImageSetMetadataFormValidation({this.nameError});

  final String? nameError;

  bool get isValid => nameError == null;
}

sealed class ImageSetMetadataDraftDiff {
  const ImageSetMetadataDraftDiff();
}

final class ImageSetMetadataDraftInvalid extends ImageSetMetadataDraftDiff {
  const ImageSetMetadataDraftInvalid(this.validation);

  final ImageSetMetadataFormValidation validation;
}

final class ImageSetMetadataDraftUnchanged extends ImageSetMetadataDraftDiff {
  const ImageSetMetadataDraftUnchanged();
}

/// 接受草稿后的投影与相对原 Image set / facets 的写入字段；`null` 表示不提交。
///
/// 名称变化时不单独出 [nameLocked]（Core 写名即 lock）。
final class ImageSetMetadataDraftChanges extends ImageSetMetadataDraftDiff {
  const ImageSetMetadataDraftChanges({
    required this.updated,
    this.name,
    this.nameLocked,
    this.authors,
  });

  /// Name writes imply a locked name in the resulting projection, as in Core.
  final ImageSet updated;
  final String? name;
  final bool? nameLocked;
  final List<String>? authors;
}
