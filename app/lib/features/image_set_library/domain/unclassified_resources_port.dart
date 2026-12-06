import 'package:hentai_library/features/image_set_library/domain/unclassified_resources.dart';

/// Read-only Unclassified resource summaries (ADR-0071); management UI deferred.
abstract class UnclassifiedResourcesPort {
  Future<UnclassifiedResourcesSummary> summarize({required String libraryId});
}
