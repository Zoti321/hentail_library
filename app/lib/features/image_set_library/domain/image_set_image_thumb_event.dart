import 'dart:typed_data';

/// Queue completion for Image set image preview thumbs (ADR-0080).
sealed class ImageSetImageThumbEvent {
  const ImageSetImageThumbEvent();
}

final class ImageSetImageThumbReady extends ImageSetImageThumbEvent {
  const ImageSetImageThumbReady({
    required this.imageSetImageId,
    this.thumbnail,
  });

  final String imageSetImageId;
  final Uint8List? thumbnail;
}
