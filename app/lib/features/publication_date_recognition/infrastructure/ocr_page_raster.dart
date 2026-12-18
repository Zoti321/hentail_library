import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'ocr_processing_budget.dart';

/// Bounded recognition raster, with a reversible mapping to source Page pixels.
class OcrPageRaster {
  const OcrPageRaster._(
    this.bytes,
    this.width,
    this.height,
    this.originalWidth,
    this.originalHeight,
  );

  final Uint8List bytes;
  final int width, height, originalWidth, originalHeight;
  double get scaleX => originalWidth / width;
  double get scaleY => originalHeight / height;

  static Future<OcrPageRaster> prepare(Uint8List bytes) async {
    if (bytes.length > OcrProcessingBudget.encodedBytes) {
      throw StateError('Page exceeds encoded image limit');
    }
    final decoder = img.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info == null ||
        info.width <= 0 ||
        info.height <= 0 ||
        info.width * info.height > OcrProcessingBudget.sourcePixels) {
      throw StateError('Invalid Page or source pixel limit exceeded');
    }
    final orientation = decoder is img.JpegDecoder
        ? img.decodeJpgExif(bytes)?.imageIfd.orientation
        : null;
    final swapped = orientation != null && orientation >= 5 && orientation <= 8;
    final originalWidth = swapped ? info.height : info.width;
    final originalHeight = swapped ? info.width : info.height;
    if (info.width * info.height <= OcrProcessingBudget.decodedPixels) {
      return OcrPageRaster._(
        bytes,
        originalWidth,
        originalHeight,
        originalWidth,
        originalHeight,
      );
    }
    // Native decoding can subsample JPEGs before the Dart image decoder allocates
    // the full raster. Keep oversized sources out of the recognition isolate.
    final scale =
        OcrProcessingBudget.rasterSide / math.max(info.width, info.height);
    final width = math.max(1, (originalWidth * scale).round());
    final height = math.max(1, (originalHeight * scale).round());
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: width,
      targetHeight: height,
      allowUpscaling: false,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final encoded = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (encoded == null) {
          throw StateError('Cannot encode recognition raster');
        }
        return OcrPageRaster._(
          encoded.buffer.asUint8List(
            encoded.offsetInBytes,
            encoded.lengthInBytes,
          ),
          frame.image.width,
          frame.image.height,
          originalWidth,
          originalHeight,
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
