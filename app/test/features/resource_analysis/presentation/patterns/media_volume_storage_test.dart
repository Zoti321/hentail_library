import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage.dart';
import 'package:test/test.dart';

LocalLibrary _lib({
  required String id,
  required String root,
  required String name,
}) {
  return (
    libraryId: id,
    kind: 'local',
    catalogKind: 'comic',
    rootPath: root,
    name: name,
    enabledResourceFormatCategories: ResourceFormatCategory.all,
    username: '',
    allowHttp: false,
    scanOnStartup: false,
    scanInterval: ScanInterval.disabled,
    pinned: false,
    sidebarOrder: 0,
  );
}

void main() {
  test('groups libraries on the same volume into one bar', () {
    const VolumeSpace cDrive = VolumeSpace(
      volumeKey: 'C:',
      mountPath: 'C:/',
      totalBytes: 1000,
      availableBytes: 400,
    );
    final List<VolumeStorageBar> bars = groupVolumeStorageBars(<LibraryVolumeContribution>[
      LibraryVolumeContribution(
        library: _lib(id: 'a', root: r'C:\Comics\A', name: 'Alpha'),
        resourceTotalSizeKnown: 100,
        volume: cDrive,
      ),
      LibraryVolumeContribution(
        library: _lib(id: 'b', root: r'C:\Comics\B', name: 'Beta'),
        resourceTotalSizeKnown: 200,
        volume: cDrive,
      ),
    ]);

    expect(bars, hasLength(1));
    expect(bars.single.volumeKey, 'C:');
    expect(bars.single.libraries, hasLength(2));
    expect(bars.single.librariesBytes, 300);
  });

  test('emits one bar per volume when libraries span disks', () {
    const VolumeSpace cDrive = VolumeSpace(
      volumeKey: 'C:',
      mountPath: 'C:/',
      totalBytes: 1000,
      availableBytes: 400,
    );
    const VolumeSpace dDrive = VolumeSpace(
      volumeKey: 'D:',
      mountPath: 'D:/',
      totalBytes: 2000,
      availableBytes: 1500,
    );
    final List<VolumeStorageBar> bars = groupVolumeStorageBars(<LibraryVolumeContribution>[
      LibraryVolumeContribution(
        library: _lib(id: 'a', root: r'C:\A', name: 'Alpha'),
        resourceTotalSizeKnown: 10,
        volume: cDrive,
      ),
      LibraryVolumeContribution(
        library: _lib(id: 'b', root: r'D:\B', name: 'Beta'),
        resourceTotalSizeKnown: 20,
        volume: dDrive,
      ),
    ]);

    expect(bars.map((VolumeStorageBar bar) => bar.volumeKey), <String>['C:', 'D:']);
    expect(bars.first.libraries.single.displayName, 'Alpha');
    expect(bars.last.libraries.single.displayName, 'Beta');
  });
}
