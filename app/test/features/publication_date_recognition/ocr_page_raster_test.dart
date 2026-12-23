import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ocr_page_raster.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('JPEG orientation uses the displayed Page coordinate system', () async {
    final source = img.Image(width: 40, height: 20);
    source.exif.imageIfd.orientation = 6;
    final raster = await OcrPageRaster.prepare(
      Uint8List.fromList(img.encodeJpg(source)),
    );
    expect((raster.originalWidth, raster.originalHeight), (20, 40));
    expect((raster.width, raster.height), (20, 40));
  });

  test(
    'large source is bounded and keeps its original coordinate scale',
    () async {
      final source = img.Image(width: 5000, height: 4000);
      final bytes = Uint8List.fromList(img.encodeJpg(source));
      final raster = await OcrPageRaster.prepare(bytes);
      expect(raster.originalWidth, 5000);
      expect(raster.originalHeight, 4000);
      expect(raster.width, 3072);
      expect(raster.height, 2458);
      final decoded = img.decodePng(raster.bytes)!;
      expect(decoded.width, raster.width);
      expect(decoded.height, raster.height);
      expect(raster.width * raster.scaleX, closeTo(5000, 0.001));
      expect(raster.height * raster.scaleY, closeTo(4000, 0.001));
    },
  );
}
