import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic_metadata/application/apply_author_detail_edit_use_case.dart';
import 'package:hentai_library/features/comic_metadata/presentation/providers/comic_metadata_repository_providers.dart';

final applyAuthorDetailEditProvider = Provider<ApplyAuthorDetailEditUseCase>(
  (ref) =>
      ApplyAuthorDetailEditUseCase(repository: ref.watch(authorRepoProvider)),
);
