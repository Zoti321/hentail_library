import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'ocr_processing_budget.dart';

class OcrBox {
  const OcrBox(this.left, this.top, this.right, this.bottom);
  final int left, top, right, bottom;
  int get width => right - left;
  int get height => bottom - top;
  Map<String, int> toJson() => {
    'left': left,
    'top': top,
    'right': right,
    'bottom': bottom,
  };
}

/// Paddle DB preprocessing and CTC decoding. Coordinates remain in Page pixels.
class PaddleImagePipeline {
  static Float32List tensor(img.Image image, {required bool detection}) {
    final plane = image.width * image.height;
    final result = Float32List(plane * 3);
    const mean = [0.485, 0.456, 0.406];
    const std = [0.229, 0.224, 0.225];
    for (final pixel in image) {
      // Paddle inference reads OpenCV BGR. Keep the published model convention.
      final values = [pixel.b, pixel.g, pixel.r];
      final index = pixel.y * image.width + pixel.x;
      for (var c = 0; c < 3; c++) {
        final value = values[c] / 255.0;
        result[c * plane + index] = detection
            ? (value - mean[c]) / std[c]
            : (value - 0.5) / 0.5;
      }
    }
    return result;
  }

  static img.Image detectionImage(img.Image page) {
    final scale = math.min(
      1.0,
      OcrProcessingBudget.detectorSide / math.max(page.width, page.height),
    );
    final width = math.max(32, (page.width * scale / 32).round() * 32);
    final height = math.max(32, (page.height * scale / 32).round() * 32);
    return img.copyResize(
      page,
      width: width,
      height: height,
      interpolation: img.Interpolation.linear,
    );
  }

  static img.Image recognitionImage(img.Image crop) {
    final naturalWidth =
        (OcrProcessingBudget.recognitionHeight * crop.width / crop.height)
            .ceil();
    if (naturalWidth > OcrProcessingBudget.recognitionWidth) {
      throw StateError('Text line exceeds bounded OCR width');
    }
    final width = math.max(32, naturalWidth);
    final image = img.Image(
      width: width,
      height: OcrProcessingBudget.recognitionHeight,
    );
    img.fill(image, color: img.ColorRgb8(127, 127, 127));
    img.compositeImage(
      image,
      img.copyResize(
        crop,
        width: naturalWidth,
        height: OcrProcessingBudget.recognitionHeight,
        interpolation: img.Interpolation.linear,
      ),
    );
    return image;
  }

  /// DB probability components, padded toward the text boundary (DB unclip).
  /// Fail rather than silently truncate a page beyond the processing budget.
  static List<OcrBox> detectionBoxes(
    List<Object?> rows,
    int pageWidth,
    int pageHeight,
  ) {
    final height = rows.length;
    if (height == 0) return [];
    final width = (rows.first as List).length;
    if (width * height >
        OcrProcessingBudget.detectorSide * OcrProcessingBudget.detectorSide) {
      throw StateError('Unexpected detector output dimensions');
    }
    final visited = Uint8List(width * height);
    final queue = Int32List(width * height);
    final result = <OcrBox>[];
    double score(int x, int y) => (rows[y] as List)[x] as double;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final seed = y * width + x;
        if (visited[seed] != 0 ||
            score(x, y) < OcrProcessingBudget.detectorThreshold) {
          continue;
        }
        var head = 0, tail = 1;
        queue.first = seed;
        visited[seed] = 1;
        var minX = x, maxX = x, minY = y, maxY = y;
        var sum = 0.0, count = 0;
        while (head < tail) {
          final index = queue[head++], cx = index % width, cy = index ~/ width;
          minX = math.min(minX, cx);
          maxX = math.max(maxX, cx);
          minY = math.min(minY, cy);
          maxY = math.max(maxY, cy);
          sum += score(cx, cy);
          count++;
          for (var dy = -1; dy <= 1; dy++) {
            for (var dx = -1; dx <= 1; dx++) {
              final nx = cx + dx, ny = cy + dy;
              if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
              final ni = ny * width + nx;
              if (visited[ni] == 0 &&
                  score(nx, ny) >= OcrProcessingBudget.detectorThreshold) {
                visited[ni] = 1;
                queue[tail++] = ni;
              }
            }
          }
        }
        if (count < 6 ||
            sum / count < OcrProcessingBudget.boxThreshold ||
            maxX - minX < 2 ||
            maxY - minY < 2) {
          continue;
        }
        final pad = math.max(
          2,
          (math.min(maxX - minX, maxY - minY) * 0.6).round(),
        );
        final left = ((minX - pad) * pageWidth / width).floor().clamp(
          0,
          pageWidth - 1,
        );
        final top = ((minY - pad) * pageHeight / height).floor().clamp(
          0,
          pageHeight - 1,
        );
        final right = ((maxX + pad + 1) * pageWidth / width).ceil().clamp(
          left + 1,
          pageWidth,
        );
        final bottom = ((maxY + pad + 1) * pageHeight / height).ceil().clamp(
          top + 1,
          pageHeight,
        );
        result.add(OcrBox(left, top, right, bottom));
        if (result.length > OcrProcessingBudget.regions) {
          throw StateError(
            'Page exceeds 256 OCR regions; review a smaller page',
          );
        }
      }
    }
    result.sort(
      (a, b) =>
          a.top == b.top ? a.left.compareTo(b.left) : a.top.compareTo(b.top),
    );
    return result;
  }

  static ({String text, double confidence}) decodeCtc(
    List<Object?> steps,
    List<String> dictionary,
  ) {
    final text = StringBuffer();
    var previous = -1;
    var sum = 0.0, count = 0;
    for (final Object? step in steps) {
      final probabilities = step as List;
      if (probabilities.length != dictionary.length + 2) {
        throw StateError('Recognizer dictionary does not match model');
      }
      var best = 0;
      var probability = double.negativeInfinity;
      for (var index = 0; index < probabilities.length; index++) {
        final value = (probabilities[index] as num).toDouble();
        if (!value.isFinite) throw StateError('Non-finite OCR output');
        if (value > probability) {
          probability = value;
          best = index;
        }
      }
      if (best != 0 && best != previous) {
        text.write(best == dictionary.length + 1 ? ' ' : dictionary[best - 1]);
        sum += probability;
        count++;
      }
      previous = best;
    }
    return (text: text.toString(), confidence: count == 0 ? 0 : sum / count);
  }

  /// Reflows upright vertical glyphs into a horizontal input line, retaining
  /// the original column box as evidence. This is an explicit preprocessing route.
  static img.Image? verticalLine(img.Image crop) {
    if (crop.height < crop.width * 2) return null;
    final segments = <(int, int)>[];
    int? start;
    for (var y = 0; y < crop.height; y++) {
      var ink = 0;
      for (var x = 0; x < crop.width; x++) {
        final p = crop.getPixel(x, y);
        if ((p.r + p.g + p.b) / 3 < 150) ink++;
      }
      if (ink > crop.width * 0.03) {
        start ??= y;
      } else if (start != null) {
        if (y - start > 2) segments.add((start, y));
        start = null;
      }
    }
    if (start != null) segments.add((start, crop.height));
    if (segments.length < 2 || segments.length > 64) return null;
    final result = img.Image(
      width: 48 * segments.length,
      height: OcrProcessingBudget.recognitionHeight,
    );
    img.fill(result, color: img.ColorRgb8(255, 255, 255));
    for (var i = 0; i < segments.length; i++) {
      final (top, bottom) = segments[i];
      final glyph = img.copyCrop(
        crop,
        x: 0,
        y: top,
        width: crop.width,
        height: bottom - top,
      );
      final scale = math.min(44 / glyph.width, 44 / glyph.height);
      final resized = img.copyResize(
        glyph,
        width: math.max(1, (glyph.width * scale).round()),
        height: math.max(1, (glyph.height * scale).round()),
      );
      img.compositeImage(
        result,
        resized,
        dstX: i * 48 + (48 - resized.width) ~/ 2,
        dstY: (48 - resized.height) ~/ 2,
      );
    }
    return result;
  }
}
