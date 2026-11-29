import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// Artwork 标题 / 外链 / Tag·Parody·Character 写入；Core 不发事件，成功后发布 catalog 变更。
class EditImageSetArtworkUseCase {
  const EditImageSetArtworkUseCase(this._port, this._events);

  final ImageSetArtworkPort _port;
  final DomainEventPublisher _events;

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
