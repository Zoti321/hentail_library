import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_opened_reader_session.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_session.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_repository.dart';

/// Opens a set-scoped or Artwork-scoped Read session and resolves the display title.
class OpenImageSetReadSessionUseCase {
  const OpenImageSetReadSessionUseCase(this._repository, this._artworks);

  final ImageSetRepository _repository;
  final ImageSetArtworkPort _artworks;

  Future<ImageSetOpenedReaderSession> call({
    required String libraryId,
    required String imageSetId,
    required int startIndex,
    String? artworkId,
  }) async {
    final ImageSetReaderSession session = await _repository.openReaderSession(
      libraryId,
      imageSetId,
      startIndex,
    );
    if (artworkId != null) {
      return _openArtwork(session, libraryId, imageSetId, artworkId);
    }
    return ImageSetOpenedReaderSession(
      libraryId: session.libraryId,
      imageSetId: session.imageSetId,
      title: await _resolveImageSetTitle(
        libraryId: libraryId,
        imageSetId: imageSetId,
      ),
      pages: session.pages,
      startIndex: session.startIndex,
    );
  }

  /// Artwork 范围：页按 Artwork 页序过滤（回收页已由 Core 排除），标题为作品名。
  Future<ImageSetOpenedReaderSession> _openArtwork(
    ImageSetReaderSession session,
    String libraryId,
    String imageSetId,
    String artworkId,
  ) async {
    final List<ImageSetArtwork> artworks = await _artworks.listArtworks(
      libraryId: libraryId,
      imageSetId: imageSetId,
    );
    final ImageSetArtwork artwork = artworks.firstWhere(
      (ImageSetArtwork a) => a.artworkId == artworkId,
      orElse: () => throw StateError('artwork not found: $artworkId'),
    );
    final Map<String, ImageSetImage> byId = <String, ImageSetImage>{
      for (final ImageSetImage image in session.pages)
        image.imageSetImageId: image,
    };
    final List<ImageSetImage> ordered = <ImageSetImage>[
      for (final String id in artwork.pageImageIds)
        if (byId[id] != null) byId[id]!,
    ];
    return ImageSetOpenedReaderSession(
      libraryId: session.libraryId,
      imageSetId: session.imageSetId,
      title: artwork.title,
      pages: ordered,
      startIndex: 0,
    );
  }

  Future<String> _resolveImageSetTitle({
    required String libraryId,
    required String imageSetId,
  }) async {
    final List<ImageSet> sets = await _repository.listImageSets(libraryId);
    for (final ImageSet set in sets) {
      if (set.imageSetId == imageSetId) {
        final String name = set.name.trim();
        if (name.isNotEmpty) {
          return name;
        }
        break;
      }
    }
    return imageSetId;
  }
}
