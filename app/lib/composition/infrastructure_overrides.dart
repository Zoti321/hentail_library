import 'package:hentai_library/features/comic/infrastructure/repositories/comic_smart_facet_preferences_repository_impl.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_smart_facet_preferences_provider.dart';
import 'package:hentai_library/features/home/infrastructure/repositories/home_alert_dismiss_repository_impl.dart';
import 'package:hentai_library/features/home/infrastructure/repositories/home_probe_preferences_repository_impl.dart';
import 'package:hentai_library/features/home/presentation/providers/home_alert_dismiss_repository_provider.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_preferences_provider.dart';
import 'package:hentai_library/shared/presentation/providers/comic_read_query_provider.dart';
import 'package:hentai_library/composition/modules/comic/comic_browse_repository_factory.dart';
import 'package:hentai_library/composition/modules/comic/comic_read_query.dart';
import 'package:hentai_library/composition/modules/comic/comic_thumbnail_repository_factory.dart';
import 'package:hentai_library/composition/modules/comic_metadata/comic_metadata_repository_factory.dart';
import 'package:hentai_library/composition/modules/comic_trash/comic_trash_repository_factory.dart';
import 'package:hentai_library/composition/modules/comic_collection/comic_collection_repository_factory.dart';
import 'package:hentai_library/composition/modules/home/home_page_repository_factory.dart';
import 'package:hentai_library/composition/modules/home/home_scan_command_factory.dart';
import 'package:hentai_library/features/home/presentation/providers/home_scan_library_command_provider.dart';
import 'package:hentai_library/composition/modules/library_admin/remote_library_credentials_port_factory.dart';
import 'package:hentai_library/composition/modules/library_admin/library_repository_factory.dart';
import 'package:hentai_library/composition/modules/reader/comic_page_source_port_factory.dart';
import 'package:hentai_library/composition/modules/reader/image_set_read_port_factory.dart';
import 'package:hentai_library/composition/modules/reader/native_reader_port_factory.dart';
import 'package:hentai_library/composition/modules/reading_history/reading_history_repository_factory.dart';
import 'package:hentai_library/composition/modules/series/series_repository_factory.dart';
import 'package:hentai_library/composition/platform_overrides.dart';
import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/composition/adapters/comic_trash_reader_session_adapter.dart';
import 'package:hentai_library/features/reader/public.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/comic_collection/public.dart';
import 'package:hentai_library/features/comic_metadata/public.dart';
import 'package:hentai_library/features/comic/public.dart';
import 'package:hentai_library/features/series/public.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/features/home/public.dart';
import 'package:hentai_library/features/reading_history/public.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:hentai_library/composition/modules/publication_date_recognition/recognition_gateway_factory.dart';
import 'package:hentai_library/features/publication_date_recognition/public/providers.dart';
import 'package:hentai_library/shared/presentation/providers/domain_event_bus_providers.dart';

List<Override> infrastructureOverrides() => <Override>[
  publicationRecognitionGatewayProvider.overrideWith(
    (ref) =>
        createPublicationRecognitionGateway(ref.read(domainEventBusProvider)),
  ),
  ...platformOverrides(),
  homeAlertDismissRepositoryProvider.overrideWith(
    (ref) => const HomeAlertDismissRepositoryImpl(),
  ),
  homeProbePreferencesRepositoryProvider.overrideWith(
    (ref) => const HomeProbePreferencesRepositoryImpl(),
  ),
  comicSmartFacetPreferencesRepositoryProvider.overrideWith(
    (ref) => const ComicSmartFacetPreferencesRepositoryImpl(),
  ),
  ...libraryBrowsePreferencesOverrides(),
  remoteLibraryCredentialsPortProvider.overrideWith(
    (Ref ref) =>
        createRemoteLibraryCredentialsPort(ref.read(libraryRepoProvider)),
  ),
  comicThumbnailRepoProvider.overrideWith(createComicThumbnailRepository),
  comicLookupRepositoryProvider.overrideWith(
    (Ref ref) => createComicRepository(),
  ),
  comicResourceVerificationQueryProvider.overrideWith(
    (Ref ref) => createComicResourceVerificationQuery(),
  ),
  comicReadQueryProvider.overrideWith(
    (Ref ref) => createComicReadQuery(ref.read(comicLookupRepositoryProvider)),
  ),
  comicTrashRepositoryProvider.overrideWith(
    (Ref ref) => createComicTrashRepository(),
  ),
  comicCollectionRepositoryProvider.overrideWith(
    (Ref ref) => createComicCollectionRepository(),
  ),
  comicCatalogRepositoryProvider.overrideWith(
    (Ref ref) => createComicCatalogRepository(),
  ),
  comicUserMetadataRepositoryProvider.overrideWith(
    (Ref ref) => createComicUserMetadataRepository(),
  ),
  seriesRepoProvider.overrideWith((Ref ref) => createSeriesRepository()),
  tagRepoProvider.overrideWith(
    (Ref ref) => createTagRepository(
      namedFacets: ref.read(namedFacetManagementRepoProvider),
    ),
  ),
  authorRepoProvider.overrideWith(
    (Ref ref) => createAuthorRepository(
      namedFacets: ref.read(namedFacetManagementRepoProvider),
    ),
  ),
  namedFacetManagementRepoProvider.overrideWith(
    (Ref ref) => createNamedFacetManagementRepository(),
  ),
  parodyRepoProvider.overrideWith(
    (Ref ref) => createNamedFacetDictionaryRepository(NamedFacetKind.parody),
  ),
  characterRepoProvider.overrideWith(
    (Ref ref) => createNamedFacetDictionaryRepository(NamedFacetKind.character),
  ),
  libraryRepoProvider.overrideWith((Ref ref) => createLibraryRepository()),
  readingHistoryRepoProvider.overrideWith(
    (Ref ref) => createReadingHistoryRepository(),
  ),
  homePageRepoProvider.overrideWith((Ref ref) => createHomePageRepository()),
  homeAlertSyncStatusProvider.overrideWith(createHomeAlertSyncStatus),
  homeScanLibraryCommandProvider.overrideWith(createHomeScanLibraryCommand),
  nativeReaderPortProvider.overrideWith(createNativeReaderPort),
  comicTrashNativeReaderPortProvider.overrideWith(
    (Ref ref) =>
        ComicTrashReaderSessionAdapter(ref.read(nativeReaderPortProvider)),
  ),
  comicPageSourcePortProvider.overrideWith(createComicPageSourcePort),
  imageSetReadPortProvider.overrideWith(createImageSetReadPort),
];
