import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets_patch.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_metadata_form.dart';

sealed class ImageSetMetadataApplyResult {
  const ImageSetMetadataApplyResult();
}

final class ImageSetMetadataApplyInvalid extends ImageSetMetadataApplyResult {
  const ImageSetMetadataApplyInvalid(this.validation);

  final ImageSetMetadataFormValidation validation;
}

final class ImageSetMetadataApplySucceeded extends ImageSetMetadataApplyResult {
  const ImageSetMetadataApplySucceeded({
    required this.imageSet,
    this.persisted = false,
  });

  /// 本次是否实际调用了仓储写入（无字段变化时为 false）。
  final bool persisted;

  /// The accepted projection, returned only after its requested writes succeed.
  final ImageSet imageSet;
}

/// Image set 名称 / 名称锁 / Author 写入；按实体 diff 编排，不重算差异。
class EditImageSetMetadataUseCase {
  const EditImageSetMetadataUseCase({
    required this._updateName,
    required this._setNameLocked,
    required this._updateFacets,
  });

  final Future<void> Function(String imageSetId, String name) _updateName;
  final Future<void> Function(String imageSetId, {required bool locked})
  _setNameLocked;
  final Future<void> Function(String imageSetId, ImageSetFacetsPatch patch)
  _updateFacets;

  Future<ImageSetMetadataApplyResult> applyMetadataForm({
    required ImageSet original,
    required ImageSetFacets currentFacets,
    required ImageSetMetadataForm form,
  }) async {
    switch (original.metadataDiffAgainst(form, currentFacets: currentFacets)) {
      case ImageSetMetadataDraftInvalid(:final validation):
        return ImageSetMetadataApplyInvalid(validation);
      case ImageSetMetadataDraftUnchanged():
        return ImageSetMetadataApplySucceeded(imageSet: original);
      case ImageSetMetadataDraftChanges(
        :final updated,
        :final name,
        :final nameLocked,
        :final authors,
      ):
        if (name != null) {
          await _updateName(original.imageSetId, name);
        } else if (nameLocked != null) {
          await _setNameLocked(original.imageSetId, locked: nameLocked);
        }
        if (authors != null) {
          await _updateFacets(
            original.imageSetId,
            ImageSetFacetsPatch(authors: authors),
          );
        }
        return ImageSetMetadataApplySucceeded(
          imageSet: updated,
          persisted: true,
        );
    }
  }
}
