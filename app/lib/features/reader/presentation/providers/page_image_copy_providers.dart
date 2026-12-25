import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/reader/application/copy_page_image_use_case.dart';
import 'package:eromi/features/reader/presentation/providers/session_providers.dart';
import 'package:eromi/shared/presentation/providers/image_clipboard_providers.dart';

final copyPageImageUseCaseProvider = Provider<CopyPageImageUseCase>(
  (ref) => CopyPageImageUseCase(
    loadPageBytes: ref.read(openReadSessionUseCaseProvider).loadPageBytes,
    clipboardImage: ref.read(clipboardImagePortProvider),
    encodePng: ref.read(imagePngEncoderProvider),
  ),
);
