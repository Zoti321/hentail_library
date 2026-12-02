import 'dart:typed_data';

/// Stateful projection for one Image set image preview (Loading → Loaded / Error).
sealed class ImageSetImageThumbState {
  const ImageSetImageThumbState();
}

final class ImageSetImageThumbLoading extends ImageSetImageThumbState {
  const ImageSetImageThumbLoading();
}

final class ImageSetImageThumbLoaded extends ImageSetImageThumbState {
  const ImageSetImageThumbLoaded(this.bytes);

  final Uint8List bytes;
}

final class ImageSetImageThumbFailed extends ImageSetImageThumbState {
  const ImageSetImageThumbFailed({this.cause});

  final Object? cause;
}
