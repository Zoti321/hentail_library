import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/features/app_settings/public.dart';
import 'package:hentai_library/features/comic_trash/public.dart';
import 'package:hentai_library/features/image_set_library/public.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/library_admin/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/features/resource_analysis/public/providers.dart';
import 'package:hentai_library/features/resource_analysis/public/widgets.dart';
import 'package:hentai_library/features/resource_metadata/public/contracts.dart';
import 'package:hentai_library/features/resource_metadata/public/providers.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';

import '../preview/md3e_library_edit_preview_data.dart';

class ResourceMetadataMediaPreview extends StatelessWidget {
  const ResourceMetadataMediaPreview({super.key});
  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      ...domainEventBusOverrides(),
      writebackGatewayProvider.overrideWithValue(_PreviewGateway()),
      observationGatewayProvider.overrideWithValue(_PreviewObservation()),
      comicTrashRepositoryProvider.overrideWithValue(_PreviewComicTrash()),
      unclassifiedResourcesPortProvider.overrideWithValue(
        _PreviewUnclassified(),
      ),
      imageSetTrashPortProvider.overrideWithValue(_PreviewImageSetTrash()),
      appNavigatorProvider.overrideWithValue(_PreviewNavigator()),
      // ignore: riverpod_lint/scoped_providers_should_specify_dependencies
      librariesProvider.overrideWith(_PreviewLibraries.new),
      // ignore: riverpod_lint/scoped_providers_should_specify_dependencies
      settingsProvider.overrideWith(_PreviewSettings.new),
    ],
    child: const MediaPage(),
  );
}

class _PreviewLibraries extends LibrariesNotifier {
  @override
  Future<LibrariesState> build() async {
    final library = LibraryEditPreviewData.sampleLocalLibrary;
    return LibrariesState(
      libraries: [
        library,
        (
          libraryId: 'local-2',
          kind: 'local',
          catalogKind: 'comic',
          rootPath: '/Comics',
          name: '本地漫画库',
          enabledResourceFormatCategories: ResourceFormatCategory.all,
          username: '',
          allowHttp: false,
          scanOnStartup: false,
          scanInterval: ScanInterval.disabled,
          pinned: false,
          sidebarOrder: 1,
        ),
        (
          libraryId: 'local-images',
          kind: 'local',
          catalogKind: 'image_set',
          rootPath: '/Images',
          name: '本地图集库',
          enabledResourceFormatCategories: const <ResourceFormatCategory>[],
          username: '',
          allowHttp: false,
          scanOnStartup: false,
          scanInterval: ScanInterval.disabled,
          pinned: false,
          sidebarOrder: 2,
        ),
      ],
    );
  }
}

class _PreviewSettings extends SettingsNotifier {
  @override
  Future<AppSetting> build() async => AppSetting();
}

class _PreviewGateway implements WritebackGateway {
  final Map<String, bool> _enabled = {'lab-local-1': true};
  @override
  Future<bool> isEnabled(String libraryId) async =>
      _enabled[libraryId] ?? false;
  @override
  Future<void> setEnabled(String libraryId, bool enabled) async =>
      _enabled[libraryId] = enabled;
  @override
  Future<bool> processNext() async => false;
  @override
  Future<MediaOverview> overview({required bool showR18}) async => (
    total: 1280,
    disabled: 320,
    pending: 104,
    processing: 1,
    completed: 842,
    failed: 5,
    unsupported: 8,
    localLibraries: 2,
    enabledLibraries: _enabled.values.where((enabled) => enabled).length,
  );
}

class _PreviewObservation implements ObservationGateway {
  @override
  Future<List<MediaObservation>> query({
    required bool showR18,
    String? libraryId,
  }) async => const <MediaObservation>[];

  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async =>
      MediaCheckSummary(
        libraryId: libraryId,
        checkedCount: 0,
        lastCheckedAt: 1_700_000_000_000,
      );

  @override
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  }) async => const StorageAccountingSummary(
    catalogEntryCount: 12,
    resourceCount: 14,
    fileCount: 20,
    imagePageCount: 100,
    resourceTotalSizeKnown: 1024,
    resourceTotalSizeUnknownCount: 0,
  );

  @override
  Future<List<InventoryRow>> inventory({
    required bool showR18,
    String? libraryId,
  }) async => const <InventoryRow>[];

  @override
  Future<List<ReconciliationFinding>> reconciliationFindings({
    required bool showR18,
    String? libraryId,
  }) async => const <ReconciliationFinding>[];

  @override
  Future<VolumeSpace> volumeSpace(String path) async => const VolumeSpace(
    volumeKey: 'preview',
    mountPath: '/',
    totalBytes: 1,
    availableBytes: 1,
  );
}

class _PreviewComicTrash implements ComicTrashRepository {
  @override
  Future<TrashedComicCounts> countTrashed() async =>
      (total: 3, local: 2, remote: 1);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PreviewUnclassified implements UnclassifiedResourcesPort {
  @override
  Future<UnclassifiedResourcesSummary> summarize({
    required String libraryId,
  }) async => UnclassifiedResourcesSummary(
    libraryId: libraryId,
    total: 7,
    rootCount: 3,
    underSetCount: 4,
  );
}

class _PreviewImageSetTrash implements ImageSetTrashPort {
  @override
  Future<TrashedImageSetCounts> countTrashed() async =>
      (total: 2, local: 2, remote: 0);
}

class _PreviewNavigator implements AppNavigator {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
