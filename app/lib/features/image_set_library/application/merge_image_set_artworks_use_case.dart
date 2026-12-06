import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// Artwork 合并（页面与 Tag·Parody·Character 并集，源 Artwork 移除）；Core 不发事件，成功后发布 catalog 变更。
class MergeImageSetArtworksUseCase {
  const MergeImageSetArtworksUseCase(this._port, this._events);

  final ImageSetArtworkPort _port;
  final DomainEventPublisher _events;

  Future<void> call({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async {
    await _port.mergeArtworks(
      libraryId: libraryId,
      targetArtworkId: targetArtworkId,
      sourceArtworkIds: sourceArtworkIds,
    );
    _events.publish(const LibraryCatalogChanged());
  }
}
