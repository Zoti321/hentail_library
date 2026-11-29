import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// 回收站区域的恢复 / 彻底删除；Core 不发事件，成功后发布 catalog 变更。彻底删除会删除磁盘文件。
class ManageTrashedImageSetArtworksUseCase {
  const ManageTrashedImageSetArtworksUseCase(this._port, this._events);

  final ImageSetArtworkPort _port;
  final DomainEventPublisher _events;

  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {
    await _port.restoreArtworks(libraryId: libraryId, artworkIds: artworkIds);
    _events.publish(const LibraryCatalogChanged());
  }

  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {
    await _port.purgeArtworks(libraryId: libraryId, artworkIds: artworkIds);
    _events.publish(const LibraryCatalogChanged());
  }

  Future<void> restorePages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {
    await _port.restoreArtworkPages(
      libraryId: libraryId,
      artworkId: artworkId,
      pageImageIds: pageImageIds,
    );
    _events.publish(const LibraryCatalogChanged());
  }

  Future<void> purgePages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {
    await _port.purgeArtworkPages(
      libraryId: libraryId,
      artworkId: artworkId,
      pageImageIds: pageImageIds,
    );
    _events.publish(const LibraryCatalogChanged());
  }
}
