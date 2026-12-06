import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/load_image_set_catalog_page_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/manage_trashed_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/merge_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/reorganize_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/load_image_set_facets_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/load_image_set_library_gates_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/load_image_set_images_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/copy_images_into_image_set_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/delete_image_set_images_on_disk_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/load_image_sets_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/open_image_set_reader_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/set_image_set_resource_mutation_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/set_image_set_name_locked_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/sync_image_set_library_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/trash_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/update_image_set_facets_use_case.dart';
import 'package:hentai_library/features/image_set_library/application/update_image_set_name_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_bus_providers.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/adapters/image_set_trash_frb_adapter.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/adapters/image_set_artwork_frb_adapter.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/adapters/image_set_ingest_frb_adapter.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/gateways/image_set_facet_dictionary_gateway.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_facet_dictionary_providers.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/adapters/unclassified_resources_frb_adapter.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_ingest_providers.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/repositories/image_set_browse_preferences_repository_impl.dart';
import 'package:hentai_library/features/image_set_library/infrastructure/repositories/image_set_repository_impl.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_media_summary_providers.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:riverpod/misc.dart' show Override;

/// image_set_library owner：目录 query、同步 command 与 Reader 入口回调绑定。
List<Override> imageSetLibraryOverrides() {
  const ImageSetRepositoryImpl repository = ImageSetRepositoryImpl();
  final LoadImageSetsUseCase loadSets = LoadImageSetsUseCase(repository);
  final LoadImageSetCatalogPageUseCase loadCatalogPage =
      LoadImageSetCatalogPageUseCase(repository);
  final LoadImageSetFacetsUseCase loadFacets = LoadImageSetFacetsUseCase(
    repository,
  );
  final LoadImageSetImagesUseCase loadImages = LoadImageSetImagesUseCase(
    repository,
  );
  final OpenImageSetReaderUseCase openReader = OpenImageSetReaderUseCase(
    repository,
  );
  final LoadImageSetPageBytesUseCase loadBytes = LoadImageSetPageBytesUseCase(
    repository,
  );
  final LoadImageSetLibraryGatesUseCase loadGates =
      LoadImageSetLibraryGatesUseCase(repository);
  final SetImageSetResourceMutationUseCase setResourceMutation =
      SetImageSetResourceMutationUseCase(repository);
  return <Override>[
    unclassifiedResourcesPortProvider.overrideWithValue(
      const UnclassifiedResourcesFrbAdapter(),
    ),
    imageSetTrashPortProvider.overrideWithValue(
      const ImageSetTrashFrbAdapter(),
    ),
    imageSetIngestPortProvider.overrideWithValue(
      const ImageSetIngestFrbAdapter(),
    ),
    imageSetIngestUseCaseProvider.overrideWith(
      (Ref ref) => ImageSetIngestUseCase(
        ref.read(imageSetIngestPortProvider),
        ref.read(domainEventBusProvider),
      ),
    ),
    imageSetArtworkPortProvider.overrideWithValue(
      const ImageSetArtworkFrbAdapter(),
    ),
    imageSetTrashArtworksCommandProvider.overrideWith(
      (Ref ref) => TrashImageSetArtworksUseCase(
        ref.read(imageSetArtworkPortProvider),
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetMergeArtworksCommandProvider.overrideWith(
      (Ref ref) => MergeImageSetArtworksUseCase(
        ref.read(imageSetArtworkPortProvider),
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetManageTrashedArtworksProvider.overrideWith(
      (Ref ref) => ManageTrashedImageSetArtworksUseCase(
        ref.read(imageSetArtworkPortProvider),
        ref.read(domainEventBusProvider),
      ),
    ),
    imageSetReorganizeArtworkProvider.overrideWith(
      (Ref ref) => ReorganizeImageSetArtworkUseCase(
        ref.read(imageSetArtworkPortProvider),
        ref.read(domainEventBusProvider),
      ),
    ),
    imageSetEditArtworkProvider.overrideWith(
      (Ref ref) => EditImageSetArtworkUseCase(
        ref.read(imageSetArtworkPortProvider),
        ref.read(domainEventBusProvider),
      ),
    ),
    imageSetFacetDictionaryPortProvider.overrideWithValue(
      const ImageSetFacetDictionaryGateway(),
    ),
    imageSetListQueryProvider.overrideWithValue(loadSets.call),
    imageSetCatalogPageQueryProvider.overrideWithValue(loadCatalogPage.call),
    imageSetBrowsePreferencesRepositoryProvider.overrideWithValue(
      const ImageSetBrowsePreferencesRepositoryImpl(),
    ),
    imageSetFacetsQueryProvider.overrideWithValue(loadFacets.call),
    imageSetUpdateNameCommandProvider.overrideWith(
      (Ref ref) => UpdateImageSetNameUseCase(
        repository,
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetSetNameLockedCommandProvider.overrideWith(
      (Ref ref) => SetImageSetNameLockedUseCase(
        repository,
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetUpdateFacetsCommandProvider.overrideWith(
      (Ref ref) => UpdateImageSetFacetsUseCase(
        repository,
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetLibraryGatesQueryProvider.overrideWithValue(loadGates.call),
    imageSetSetResourceMutationCommandProvider.overrideWithValue(
      setResourceMutation.call,
    ),
    imageSetCopyImagesInCommandProvider.overrideWith(
      (Ref ref) => CopyImagesIntoImageSetUseCase(
        repository,
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetDeleteImagesOnDiskCommandProvider.overrideWith(
      (Ref ref) => DeleteImageSetImagesOnDiskUseCase(
        repository,
        ref.read(domainEventBusProvider),
      ).call,
    ),
    imageSetImagesQueryProvider.overrideWithValue(loadImages.call),
    syncImageSetLibraryCommandProvider.overrideWith(
      (Ref ref) =>
          (String libraryId) => SyncImageSetLibraryUseCase(
            startScan: ref.read(startLibraryScanCommandProvider),
            readSyncState: () => ref.read(librarySyncStateProvider),
          ).call(libraryId),
    ),
    imageSetReaderSessionQueryProvider.overrideWithValue(openReader.call),
    imageSetPageBytesQueryProvider.overrideWithValue(loadBytes.call),
    imageSetEnsureCoverQueryProvider.overrideWithValue(
      bindImageSetEnsureCover(repository),
    ),
    imageSetFindCoverQueryProvider.overrideWithValue(
      bindImageSetFindCover(repository),
    ),
    imageSetEnsureImageThumbQueryProvider.overrideWithValue(
      bindImageSetEnsureImageThumb(repository),
    ),
    imageSetFindImageThumbQueryProvider.overrideWithValue(
      bindImageSetFindImageThumb(repository),
    ),
    imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
      bindImageSetWatchImageThumbEvents(repository),
    ),
    imageSetReaderEntryCommandProvider.overrideWith(
      (Ref ref) => (ImageSetReaderEntry entry) {
        final String imageId = entry.imageSetImageId.trim();
        ref
            .read(appNavigatorProvider)
            .openImageSetReader(
              libraryId: entry.libraryId,
              imageSetId: entry.imageSetId,
              startIndex: entry.index,
              imageSetImageId: imageId.isEmpty ? null : imageId,
              artworkId: entry.artworkId,
            );
      },
    ),
  ];
}
