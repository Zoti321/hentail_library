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

enum MediaPreviewState {
  overview,
  empty,
  unchecked,
  checkFailure,
  sharedVolume,
  volumeFailure,
  invalidCapacity,
  remoteOnly,
  allUnknown,
  writebackNoLocalLibraries,
  writebackNoResources,
  writebackAllDisabled,
  writebackAllUnsupported,
}

class ResourceMetadataMediaPreview extends StatelessWidget {
  const ResourceMetadataMediaPreview({
    super.key,
    this.state = MediaPreviewState.overview,
  });

  final MediaPreviewState state;
  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      ...domainEventBusOverrides(),
      writebackGatewayProvider.overrideWithValue(_PreviewGateway(state: state)),
      observationGatewayProvider.overrideWithValue(_PreviewObservation(state)),
      comicTrashRepositoryProvider.overrideWithValue(
        _PreviewComicTrash(empty: state == MediaPreviewState.empty),
      ),
      unclassifiedResourcesPortProvider.overrideWithValue(
        _PreviewUnclassified(),
      ),
      imageSetTrashPortProvider.overrideWithValue(_PreviewImageSetTrash()),
      appNavigatorProvider.overrideWithValue(_PreviewNavigator()),
      // ignore: riverpod_lint/scoped_providers_should_specify_dependencies
      librariesProvider.overrideWith(
        () => _PreviewLibraries(previewState: state),
      ),
      // ignore: riverpod_lint/scoped_providers_should_specify_dependencies
      settingsProvider.overrideWith(_PreviewSettings.new),
    ],
    child: const MediaPage(),
  );
}

class _PreviewLibraries extends LibrariesNotifier {
  _PreviewLibraries({required this.previewState});

  final MediaPreviewState previewState;
  @override
  Future<LibrariesState> build() async {
    if (previewState == MediaPreviewState.empty) {
      return const LibrariesState(libraries: []);
    }
    if (previewState == MediaPreviewState.remoteOnly ||
        previewState == MediaPreviewState.writebackNoLocalLibraries) {
      return LibrariesState(
        libraries: [LibraryEditPreviewData.sampleRemoteLibrary],
      );
    }
    final library = LibraryEditPreviewData.sampleLocalLibrary;
    return LibrariesState(
      libraries: [
        library,
        (
          libraryId: 'local-2',
          kind: 'local',
          catalogKind: 'comic',
          rootPath: r'E:\Comics',
          name: '本地漫画库',
          enabledResourceFormatCategories: ResourceFormatCategory.all,
          username: '',
          allowHttp: false,
          scanOnStartup: false,
          scanInterval: ScanInterval.disabled,
          pinned: false,
          sidebarOrder: 1,
        ),
        LibraryEditPreviewData.sampleRemoteLibrary,
      ],
    );
  }
}

class _PreviewSettings extends SettingsNotifier {
  @override
  Future<AppSetting> build() async => AppSetting();
}

class _PreviewGateway implements WritebackGateway {
  _PreviewGateway({required this.state});

  final MediaPreviewState state;
  bool get _empty =>
      state == MediaPreviewState.empty ||
      state == MediaPreviewState.remoteOnly ||
      state == MediaPreviewState.writebackNoLocalLibraries ||
      state == MediaPreviewState.writebackNoResources;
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
  Future<MediaOverview> overview({required bool showR18}) async {
    return switch (state) {
      MediaPreviewState.writebackNoLocalLibraries => (
        total: 0,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 0,
        enabledLibraries: 0,
      ),
      MediaPreviewState.writebackNoResources => (
        total: 0,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 2,
        enabledLibraries: 1,
      ),
      MediaPreviewState.writebackAllDisabled => (
        total: 1280,
        disabled: 1280,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 2,
        enabledLibraries: 0,
      ),
      MediaPreviewState.writebackAllUnsupported => (
        total: 8,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 8,
        localLibraries: 2,
        enabledLibraries: 2,
      ),
      _ when _empty => (
        total: 0,
        disabled: 0,
        pending: 0,
        processing: 0,
        completed: 0,
        failed: 0,
        unsupported: 0,
        localLibraries: 0,
        enabledLibraries: 0,
      ),
      _ => (
        total: 1280,
        disabled: 320,
        pending: 104,
        processing: 1,
        completed: 842,
        failed: 5,
        unsupported: 8,
        localLibraries: 2,
        enabledLibraries: _enabled.values.where((enabled) => enabled).length,
      ),
    };
  }
}

class _PreviewObservation implements ObservationGateway {
  _PreviewObservation(this.state);

  final MediaPreviewState state;
  bool _checked = false;
  bool _capacityFailedOnce = false;
  static const _gb = 1024 * 1024 * 1024;
  static final _checkedAt = DateTime(2026, 12, 4, 9, 40).millisecondsSinceEpoch;

  @override
  Future<List<MediaObservation>> query({
    required bool showR18,
    String? libraryId,
  }) async =>
      state == MediaPreviewState.empty ||
          state == MediaPreviewState.writebackNoResources ||
          (state == MediaPreviewState.unchecked && !_checked)
      ? const []
      : [
          MediaObservation(
            resourceKey: 'comic:preview',
            libraryId: 'lab-local-1',
            resourceKind: 'comic',
            accessibility: MediaObservationAccessibility.accessible,
            lastCheckedAt: _checkedAt,
          ),
        ];

  @override
  Future<MediaCheckSummary> checkLibrary(String libraryId) async {
    if (state == MediaPreviewState.checkFailure) {
      throw StateError('Preview: library is unreachable');
    }
    _checked = true;
    return MediaCheckSummary(
      libraryId: libraryId,
      checkedCount: 1280,
      lastCheckedAt: _checkedAt,
    );
  }

  @override
  Future<StorageAccountingSummary> storageAccounting({
    required bool showR18,
    String? libraryId,
  }) async {
    final empty =
        state == MediaPreviewState.empty ||
        state == MediaPreviewState.writebackNoResources;
    final remoteOnly =
        state == MediaPreviewState.remoteOnly ||
        state == MediaPreviewState.writebackNoLocalLibraries;
    final resources = empty
        ? 0
        : switch (libraryId) {
            'lab-local-1' => 960,
            'local-2' => 320,
            'lab-remote-1' => 304,
            _ => remoteOnly ? 304 : 1584,
          };
    return StorageAccountingSummary(
      catalogEntryCount: empty
          ? 0
          : remoteOnly
          ? 304
          : 1600,
      resourceCount: resources,
      fileCount: empty
          ? 0
          : remoteOnly
          ? 450
          : 2416,
      imagePageCount: empty
          ? 0
          : remoteOnly
          ? 12640
          : 98640,
      resourceTotalSizeKnown: empty || state == MediaPreviewState.allUnknown
          ? 0
          : switch (libraryId) {
              'lab-local-1' => 96 * _gb,
              'local-2' => 48 * _gb,
              'lab-remote-1' => 24 * _gb,
              _ => (remoteOnly ? 24 : 168) * _gb,
            },
      resourceTotalSizeUnknownCount: empty
          ? 0
          : state == MediaPreviewState.allUnknown
          ? resources
          : remoteOnly || libraryId == null
          ? 3
          : 1,
    );
  }

  @override
  Future<List<InventoryRow>> inventory({
    required bool showR18,
    String? libraryId,
  }) async => const [];

  @override
  Future<List<ReconciliationFinding>> reconciliationFindings({
    required bool showR18,
    String? libraryId,
  }) async =>
      state == MediaPreviewState.empty ||
          state == MediaPreviewState.writebackNoResources
      ? const []
      : [
          ReconciliationFinding(
            kind: state == MediaPreviewState.unchecked && !_checked
                ? ReconciliationFindingKind.unchecked
                : ReconciliationFindingKind.missingResource,
            libraryId: 'lab-local-1',
            resourceKey: 'comic:missing',
            resourceKind: 'comic',
            catalogEntryId: 'missing',
          ),
          const ReconciliationFinding(
            kind: ReconciliationFindingKind.inaccessible,
            libraryId: 'local-2',
            resourceKey: 'comic:inaccessible',
            resourceKind: 'comic',
            catalogEntryId: 'inaccessible',
          ),
        ];

  @override
  Future<VolumeSpace> volumeSpace(String path) async {
    if (state == MediaPreviewState.volumeFailure &&
        path.startsWith('E:') &&
        !_capacityFailedOnce) {
      _capacityFailedOnce = true;
      throw StateError('Preview: volume capacity is unavailable');
    }
    if (state == MediaPreviewState.invalidCapacity && path.startsWith('E:')) {
      return const VolumeSpace(
        volumeKey: 'E:',
        mountPath: r'E:\',
        totalBytes: 0,
        availableBytes: 0,
      );
    }
    if (path.startsWith('E:') && state != MediaPreviewState.sharedVolume) {
      return const VolumeSpace(
        volumeKey: 'E:',
        mountPath: r'E:\',
        totalBytes: 512 * _gb,
        availableBytes: 288 * _gb,
      );
    }
    return const VolumeSpace(
      volumeKey: 'D:',
      mountPath: r'D:\',
      totalBytes: 1024 * _gb,
      availableBytes: 640 * _gb,
    );
  }
}

class _PreviewComicTrash implements ComicTrashRepository {
  _PreviewComicTrash({required this.empty});

  final bool empty;
  @override
  Future<TrashedComicCounts> countTrashed() async =>
      empty ? (total: 0, local: 0, remote: 0) : (total: 3, local: 2, remote: 1);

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
