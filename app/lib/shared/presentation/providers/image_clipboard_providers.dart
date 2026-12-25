import 'package:eromi/shared/application/contracts/image_png_encoder.dart';
import 'package:eromi/shared/domain/clipboard_image_port.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final Provider<ClipboardImagePort> clipboardImagePortProvider =
    requiredProvider('clipboardImagePortProvider');
final Provider<ImagePngEncoder> imagePngEncoderProvider = requiredProvider(
  'imagePngEncoderProvider',
);
