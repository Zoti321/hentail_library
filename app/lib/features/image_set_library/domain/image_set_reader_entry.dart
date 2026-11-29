/// 从 Image set 缩略图发起 Reader 的入口参数（catalog 顺序的 index 即起始页）。
class ImageSetReaderEntry {
  const ImageSetReaderEntry({
    required this.libraryId,
    required this.imageSetId,
    required this.imageSetImageId,
    required this.index,
    this.artworkId,
  });

  final String libraryId;
  final String imageSetId;
  final String imageSetImageId;

  /// 在所属 Image set 中的顺序位置（从 0 开始）。
  final int index;

  /// Artwork 范围阅读（仅该 Artwork 的未回收页，标题为作品名）；null 为整套阅读。
  final String? artworkId;
}
