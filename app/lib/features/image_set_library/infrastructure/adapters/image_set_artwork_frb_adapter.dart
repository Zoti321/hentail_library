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
            ))
            .map(
              (artwork.ArtworkDto dto) => ImageSetArtwork(
                artworkId: dto.artworkId,
                title: dto.title,
                pageImageIds: dto.pageImageIds,
                links: dto.links,
              ),
            )
            .toList(),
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

  @override
  Future<List<TrashedArtworkEntry>> listTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) => guardFrb(
    () async =>
        (await artwork.listTrashedArtworkEntriesFrb(
              libraryId: libraryId,
              imageSetId: imageSetId,
            ))
            .map(
              (artwork.TrashedArtworkEntryDto dto) => TrashedArtworkEntry(
                artworkId: dto.artworkId,
                title: dto.title,
                artworkTrashed: dto.artworkTrashed,
                trashedPageImageIds: dto.trashedPageImageIds,
              ),
            )
            .toList(),
    fallbackMessage: '读取回收站作品失败',
  );

  @override
  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) => guardFrb(
    () => artwork.restoreArtworksFrb(
      libraryId: libraryId,
      artworkIds: artworkIds,
    ),
    fallbackMessage: '恢复作品失败',
  );

  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) => guardFrb(
    () =>
        artwork.purgeArtworksFrb(libraryId: libraryId, artworkIds: artworkIds),
    fallbackMessage: '彻底删除作品失败',
  );

  @override
  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) => guardFrb(
    () => artwork.restoreArtworkPagesFrb(
      libraryId: libraryId,
      artworkId: artworkId,
      pageImageIds: pageImageIds,
    ),
    fallbackMessage: '恢复页面失败',
  );

  @override
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) => guardFrb(
    () => artwork.purgeArtworkPagesFrb(
      libraryId: libraryId,
      artworkId: artworkId,
      pageImageIds: pageImageIds,
    ),
    fallbackMessage: '彻底删除页面失败',
  );

  @override
  Future<String> splitArtwork({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) => guardFrb(() async {
    final artwork.ArtworkDto dto = await artwork.splitArtworkFrb(
      libraryId: libraryId,
      artworkId: artworkId,
      pageImageIds: pageImageIds,
    );
    return dto.artworkId;
  }, fallbackMessage: '拆分作品失败');

  @override
  Future<void> moveArtworkPages({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
  }) => guardFrb(
    () => artwork.moveArtworkPagesFrb(
      libraryId: libraryId,
      fromArtworkId: fromArtworkId,
      toArtworkId: toArtworkId,
      pageImageIds: pageImageIds,
    ),
    fallbackMessage: '移动页面失败',
  );

  @override
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) => guardFrb(() async {
    await artwork.mergeArtworksFrb(
      libraryId: libraryId,
      targetArtworkId: targetArtworkId,
      sourceArtworkIds: sourceArtworkIds,
    );
  }, fallbackMessage: '合并作品失败');

  @override
  Future<ImageSetArtworkFacets> getArtworkFacets({
    required String libraryId,
    required String artworkId,
  }) => guardFrb(() async {
    final artwork.ArtworkFacetsDto dto = await artwork.getArtworkFacetsFrb(
      libraryId: libraryId,
      artworkId: artworkId,
    );
    return ImageSetArtworkFacets(
      tags: dto.tags,
      parodies: dto.parodies,
      characters: dto.characters,
    );
  }, fallbackMessage: '读取作品元数据失败');

  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) => guardFrb(
    () => artwork.updateArtworkTitleFrb(
      libraryId: libraryId,
      artworkId: artworkId,
      title: title,
    ),
    fallbackMessage: '保存作品标题失败',
  );

  @override
  Future<void> updateArtworkLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  }) => guardFrb(
    () => artwork.updateArtworkLinksFrb(
      libraryId: libraryId,
      artworkId: artworkId,
      urls: urls,
    ),
    fallbackMessage: '保存外链失败',
  );

  @override
  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) => guardFrb(
    () => artwork.updateArtworkFacetsFrb(
      libraryId: libraryId,
      artworkId: artworkId,
      patch: artwork.UpdateArtworkFacetsDto(
        tags: facets.tags,
        parodies: facets.parodies,
        characters: facets.characters,
      ),
    ),
    fallbackMessage: '保存作品标签失败',
  );
}
