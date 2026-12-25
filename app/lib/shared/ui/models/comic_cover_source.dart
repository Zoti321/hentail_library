import 'dart:typed_data';

/// 封面展示数据：目录漫画为磁盘路径，归档为内存图像字节。
final class ComicCoverSource {
  const ComicCoverSource.file(String path)
    : filePath = path,
      memoryBytes = null;

  const ComicCoverSource.bytes(Uint8List bytes)
    : filePath = null,
      memoryBytes = bytes;

  final String? filePath;
  final Uint8List? memoryBytes;

  /// Byte-backed rebuilds can share an image. A new file source invalidates it
  /// even at the same path, since the file may have been replaced in place.
  bool hasSameImageAs(ComicCoverSource? other) =>
      identical(this, other) ||
      (memoryBytes != null && identical(memoryBytes, other?.memoryBytes));
}
