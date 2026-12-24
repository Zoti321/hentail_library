import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/reader/domain/comic_page_source_port.dart';
import 'package:eromi/features/reader/domain/image_set_read_port.dart';
import 'package:eromi/features/reader/domain/native_reader_port.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

/// reader owner 的 Port token（#515；实现由 bootstrap 注入）。

final Provider<NativeReaderPort> nativeReaderPortProvider = requiredProvider(
  'nativeReaderPortProvider',
);

final Provider<ComicPageSourcePort> comicPageSourcePortProvider =
    requiredProvider('comicPageSourcePortProvider');

final Provider<ImageSetReadPort> imageSetReadPortProvider = requiredProvider(
  'imageSetReadPortProvider',
);
