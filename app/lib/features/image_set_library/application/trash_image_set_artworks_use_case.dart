import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// Core 回收站 Artwork 不发领域事件，写入成功后由此发布 catalog 变更。
class TrashImageSetArtworksUseCase {
  const TrashImageSetArtworksUseCase(this._port, this._events);

  final ImageSetArtworkPort _port;
  final DomainEventPublisher _events;

  Future<void> call({
    required String libraryId,
    required List<String> artworkIds,
  }) async {
    await _port.trashArtworks(libraryId: libraryId, artworkIds: artworkIds);
    _events.publish(const LibraryCatalogChanged());
  }
}
