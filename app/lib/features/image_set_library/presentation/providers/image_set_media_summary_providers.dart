import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_trash_counts.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_trash_port.dart';
import 'package:hentai_library/features/image_set_library/domain/unclassified_resources.dart';
import 'package:hentai_library/features/image_set_library/domain/unclassified_resources_port.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/library_admin/public/providers.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_revisions.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

final Provider<UnclassifiedResourcesPort> unclassifiedResourcesPortProvider =
    requiredProvider('unclassifiedResourcesPortProvider');

final Provider<ImageSetTrashPort> imageSetTrashPortProvider = requiredProvider(
  'imageSetTrashPortProvider',
);

/// Media overview rollup of Unclassified resources across Local Image set libraries.
final unclassifiedMediaSummaryProvider =
    FutureProvider.autoDispose<UnclassifiedResourcesMediaTotals>((
      Ref ref,
    ) async {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      final LibrariesState? state = ref.watch(librariesProvider).asData?.value;
      final List<LocalLibrary> imageSetLibraries =
          (state?.libraries ?? const <LocalLibrary>[])
              .where(
                (LocalLibrary library) =>
                    isImageSetLibrary(library) && isLocalLibrary(library),
              )
              .toList(growable: false);
      if (imageSetLibraries.isEmpty) {
        return UnclassifiedResourcesMediaTotals.empty;
      }

      final UnclassifiedResourcesPort port = ref.watch(
        unclassifiedResourcesPortProvider,
      );
      var total = 0;
      var rootCount = 0;
      var underSetCount = 0;
      for (final LocalLibrary library in imageSetLibraries) {
        final UnclassifiedResourcesSummary summary = await port.summarize(
          libraryId: library.libraryId,
        );
        total += summary.total;
        rootCount += summary.rootCount;
        underSetCount += summary.underSetCount;
      }
      return UnclassifiedResourcesMediaTotals(
        total: total,
        rootCount: rootCount,
        underSetCount: underSetCount,
        libraryCount: imageSetLibraries.length,
      );
    });

/// Media overview Image set trash counts (ADR-0070 composition; no purge).
final imageSetTrashMediaSummaryProvider =
    FutureProvider.autoDispose<TrashedImageSetCounts>((Ref ref) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      return ref.watch(imageSetTrashPortProvider).countTrashed();
    });
