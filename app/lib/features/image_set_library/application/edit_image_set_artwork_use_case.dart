import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork_metadata_form.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

sealed class ImageSetArtworkMetadataApplyResult {
  const ImageSetArtworkMetadataApplyResult();
}

final class ImageSetArtworkMetadataApplyInvalid
    extends ImageSetArtworkMetadataApplyResult {
  const ImageSetArtworkMetadataApplyInvalid(this.validation);

  final ImageSetArtworkMetadataFormValidation validation;
}

final class ImageSetArtworkMetadataApplySucceeded
    extends ImageSetArtworkMetadataApplyResult {
  const ImageSetArtworkMetadataApplySucceeded({this.persisted = false});

  /// 本次是否实际调用了仓储写入（无字段变化时为 false）。
  final bool persisted;
}

/// Artwork 标题 / 外链 / Tag·Parody·Character 写入；Core 不发事件，成功后发布 catalog 变更。
class EditImageSetArtworkUseCase {
  const EditImageSetArtworkUseCase(this._port, this._events);

  final ImageSetArtworkPort _port;
  final DomainEventPublisher _events;

  /// 按实体 diff 编排写入；不重算差异。
  Future<ImageSetArtworkMetadataApplyResult> applyMetadataForm({
    required String libraryId,
    required ImageSetArtwork original,
    required ImageSetArtworkFacets currentFacets,
    required ImageSetArtworkMetadataForm form,
  }) async {
    switch (original.metadataDiffAgainst(
      form,
      currentFacets: currentFacets,
    )) {
      case ImageSetArtworkMetadataDraftInvalid(:final validation):
        return ImageSetArtworkMetadataApplyInvalid(validation);
      case ImageSetArtworkMetadataDraftUnchanged():
        return const ImageSetArtworkMetadataApplySucceeded();
      case ImageSetArtworkMetadataDraftChanges(
        :final title,
        :final links,
        :final facets,
      ):
        if (title != null) {
          await updateTitle(
            libraryId: libraryId,
            artworkId: original.artworkId,
            title: title,
          );
        }
        if (links != null) {
          await updateLinks(
            libraryId: libraryId,
            artworkId: original.artworkId,
            urls: links,
          );
        }
        if (facets != null) {
          await updateFacets(
            libraryId: libraryId,
            artworkId: original.artworkId,
            facets: facets,
          );
        }
        return const ImageSetArtworkMetadataApplySucceeded(persisted: true);
    }
  }

  Future<void> updateTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async {
    await _port.updateArtworkTitle(
      libraryId: libraryId,
      artworkId: artworkId,
      title: title,
    );
    _events.publish(const LibraryCatalogChanged());
  }

  Future<void> updateLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  }) async {
    await _port.updateArtworkLinks(
      libraryId: libraryId,
      artworkId: artworkId,
      urls: urls,
    );
    _events.publish(const LibraryCatalogChanged());
  }

  Future<void> updateFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) async {
    await _port.updateArtworkFacets(
      libraryId: libraryId,
      artworkId: artworkId,
      facets: facets,
    );
    _events.publish(const LibraryCatalogChanged());
  }
}
