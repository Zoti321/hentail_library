import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

final imageSetIngestPortProvider = requiredProvider<ImageSetIngestPort>(
  'imageSetIngestPortProvider',
);

final Provider<ImageSetIngestUseCase> imageSetIngestUseCaseProvider =
    requiredProvider('imageSetIngestUseCaseProvider');
