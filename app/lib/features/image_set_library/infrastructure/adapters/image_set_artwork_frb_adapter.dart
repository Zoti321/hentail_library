import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/src/rust/api/artwork.dart' as artwork;

class ImageSetArtworkFrbAdapter implements ImageSetArtworkPort {
  const ImageSetArtworkFrbAdapter();

  @override
  Future<List<ImageSetArtwork>> listArtworks({
    required String libraryId,
    required String imageSetId,
  }) => guardFrb(
    () async =>
        (await artwork.listArtworksFrb(
          libraryId: libraryId,
          imageSetId: imageSetId,
        )).map(
          (artwork.ArtworkDto dto) => ImageSetArtwork(
            artworkId: dto.artworkId,
            title: dto.title,
            pageImageIds: dto.pageImageIds,
          ),
        ).toList(),
    fallbackMessage: '读取作品列表失败',
  );

  @override
  Future<int> countTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) => guardFrb(
    () async => (await artwork.countTrashedArtworksFrb(
      libraryId: libraryId,
      imageSetId: imageSetId,
    )).toInt(),
    fallbackMessage: '读取回收站作品数失败',
  );

  @override
  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) => guardFrb(
    () =>
        artwork.trashArtworksFrb(libraryId: libraryId, artworkIds: artworkIds),
    fallbackMessage: '移入回收站失败',
  );
}
