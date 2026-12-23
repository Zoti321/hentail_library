import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:onnxruntime/onnxruntime.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/ort_float_tensor.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/paddle_image_pipeline.dart';

void main() {
  const native = bool.fromEnvironment('OCR_NATIVE_TENSOR_TEST');
  tearDownAll(() {
    if (native) OrtEnv.instance.release();
  });
  test('Float32 rows retain CTC blank, repetition and space semantics', () {
    Float32List token(int index) => Float32List.fromList([
      for (var i = 0; i < 4; i++) i == index ? 0.875 : 0.03125,
    ]);
    final result = PaddleImagePipeline.decodeCtc(
      [token(1), token(1), token(0), token(1), token(3), token(2)],
      ['A', 'B'],
    );
    expect(result, (text: 'AA B', confidence: 0.875));
  });
  test('Float32 detector rows retain independent component bounds', () {
    final rows = List.generate(12, (_) => Float32List(16));
    for (var y = 3; y <= 5; y++) {
      for (var x = 4; x <= 7; x++) {
        rows[y][x] = 0.875;
      }
    }
    final boxes = PaddleImagePipeline.detectionBoxes(rows, 160, 120);
    expect(boxes.map((box) => box.toJson()).toList(), [
      {'left': 20, 'top': 10, 'right': 100, 'bottom': 80},
    ]);
  });
  test('borrowed ONNX float data preserves shape and values', () {
    final tensor = OrtValueTensor.createTensorWithDataList(
      Float32List.fromList([0.25, -1.5, 2, 4]),
      [1, 2, 2],
    );
    try {
      final result = OrtFloatTensor.read(tensor, (values, shape) {
        expect(shape, [1, 2, 2]);
        return values.toList();
      });
      expect(result, [0.25, -1.5, 2, 4]);
    } finally {
      tensor.release();
    }
  }, skip: !native);
  test('borrow callback failure leaves the owning tensor readable', () {
    final tensor = OrtValueTensor.createTensorWithDataList(
      Float32List.fromList([0.25, 2]),
      [1, 2],
    );
    try {
      expect(
        () => OrtFloatTensor.read<void>(tensor, (values, shape) {
          expect(values.first, 0.25);
          throw StateError('consumer failed');
        }),
        throwsStateError,
      );
      expect(OrtFloatTensor.read(tensor, (values, shape) => values.toList()), [
        0.25,
        2,
      ]);
    } finally {
      tensor.release();
    }
  }, skip: !native);
  test('non-Float32 and unexpected rank fail before consuming output', () {
    final integer = OrtValueTensor.createTensorWithDataList(
      Int64List.fromList([1]),
      [1],
    );
    final rankFive = OrtValueTensor.createTensorWithDataList(
      Float32List.fromList([1]),
      [1, 1, 1, 1, 1],
    );
    try {
      for (final tensor in [integer, rankFive]) {
        expect(
          () => OrtFloatTensor.read<void>(tensor, (_, _) {
            fail('Rejected tensor must not reach the consumer');
          }),
          throwsStateError,
        );
      }
    } finally {
      integer.release();
      rankFive.release();
    }
  }, skip: !native);
}
