import 'package:hentai_library/features/image_set_library/domain/unclassified_resources.dart';
import 'package:hentai_library/features/image_set_library/domain/unclassified_resources_port.dart';
import 'package:hentai_library/infrastructure/frb/frb_call_guard.dart';
import 'package:hentai_library/src/rust/api/image_set.dart' as rust;

class UnclassifiedResourcesFrbAdapter implements UnclassifiedResourcesPort {
  const UnclassifiedResourcesFrbAdapter();

  @override
  Future<UnclassifiedResourcesSummary> summarize({
    required String libraryId,
  }) {
    return guardFrb(
      () async {
        final rust.UnclassifiedResourceSummaryDto dto =
            await rust.summarizeUnclassifiedResourcesFrb(libraryId: libraryId);
        return UnclassifiedResourcesSummary(
          libraryId: dto.libraryId,
          total: dto.total.toInt(),
          rootCount: dto.rootCount.toInt(),
          underSetCount: dto.underSetCount.toInt(),
        );
      },
      fallbackMessage: '汇总未分类资源失败',
    );
  }
}
