import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/manage_trashed_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/reorganize_image_set_artwork_use_case.dart';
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

typedef ImageSetMergeArtworksCommand = Future<void> Function({
  required String libraryId,
  required String targetArtworkId,
  required List<String> sourceArtworkIds,
});

final Provider<ImageSetMergeArtworksCommand>
imageSetMergeArtworksCommandProvider = requiredProvider(
  'imageSetMergeArtworksCommandProvider',
);

final Provider<EditImageSetArtworkUseCase> imageSetEditArtworkProvider =
    requiredProvider('imageSetEditArtworkProvider');

final Provider<ManageTrashedImageSetArtworksUseCase>
imageSetManageTrashedArtworksProvider = requiredProvider(
  'imageSetManageTrashedArtworksProvider',
);

final imageSetTrashedArtworkEntriesProvider = FutureProvider.autoDispose
    .family<List<TrashedArtworkEntry>, ImageSetArtworkScope>((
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
          .listTrashedArtworks(
            libraryId: scope.libraryId,
            imageSetId: scope.imageSetId,
          );
    });

final Provider<ReorganizeImageSetArtworkUseCase>
imageSetReorganizeArtworkProvider = requiredProvider(
  'imageSetReorganizeArtworkProvider',
);

typedef ImageSetArtworkKey = ({String libraryId, String artworkId});

final imageSetArtworkFacetsProvider = FutureProvider.autoDispose
    .family<ImageSetArtworkFacets, ImageSetArtworkKey>((
      Ref ref,
      ImageSetArtworkKey key,
    ) {
      ref.watch(
        domainEventRevisionsProvider.select(
          (DomainEventRevisionsState s) => s.catalogRevision,
        ),
      );
      return ref
          .watch(imageSetArtworkPortProvider)
          .getArtworkFacets(libraryId: key.libraryId, artworkId: key.artworkId);
    });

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
          .listArtworks(
            libraryId: scope.libraryId,
            imageSetId: scope.imageSetId,
          );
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
