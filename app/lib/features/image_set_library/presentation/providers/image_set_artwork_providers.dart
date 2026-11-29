import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_revisions.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

typedef ImageSetArtworkScope = ({String libraryId, String imageSetId});
typedef ImageSetTrashArtworksCommand = Future<void> Function({
  required String libraryId,
  required List<String> artworkIds,
});

final imageSetArtworkPortProvider = requiredProvider<ImageSetArtworkPort>(
  'imageSetArtworkPortProvider',
);

final Provider<ImageSetTrashArtworksCommand>
imageSetTrashArtworksCommandProvider = requiredProvider(
  'imageSetTrashArtworksCommandProvider',
);

final imageSetArtworksProvider = FutureProvider.autoDispose
    .family<List<ImageSetArtwork>, ImageSetArtworkScope>((
      Ref ref,
      ImageSetArtworkScope scope,
    ) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      return ref
          .watch(imageSetArtworkPortProvider)
          .listArtworks(libraryId: scope.libraryId, imageSetId: scope.imageSetId);
    });

final imageSetHiddenArtworkCountProvider = FutureProvider.autoDispose
    .family<int, ImageSetArtworkScope>((Ref ref, ImageSetArtworkScope scope) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      return ref
          .watch(imageSetArtworkPortProvider)
          .countTrashedArtworks(
            libraryId: scope.libraryId,
            imageSetId: scope.imageSetId,
          );
    });
