import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/reader/presentation/viewer/widgets/reader_image_filter_quality.dart';

void main() {
  test('Page image fidelity locks Reader sampling at FilterQuality.high', () {
    expect(kReaderPageFilterQuality, FilterQuality.high);
  });
}
