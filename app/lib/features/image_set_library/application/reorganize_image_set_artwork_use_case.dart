import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// Artwork 页面拆分 / 移动（ADR-0079 §22：拆分出的新 Artwork 复制源 T/P/C）；Core 不发事件，成功后发布 catalog 变更。
class ReorganizeImageSetArtworkUseCase {
  const ReorganizeImageSetArtworkUseCase(this._port, this._events);

  final ImageSetArtworkPort _port;
  final DomainEventPublisher _events;

  Future<String> split({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {
    final String newId = await _port.splitArtwork(
      libraryId: libraryId,
      artworkId: artworkId,
      pageImageIds: pageImageIds,
    );
    _events.publish(const LibraryCatalogChanged());
    return newId;
  }

  Future<void> move({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
  }) async {
    await _port.moveArtworkPages(
      libraryId: libraryId,
      fromArtworkId: fromArtworkId,
      toArtworkId: toArtworkId,
      pageImageIds: pageImageIds,
    );
    _events.publish(const LibraryCatalogChanged());
  }
}
