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
    final List<VolumeStorageBar> bars = groupVolumeStorageBars(
      <LibraryVolumeContribution>[
        LibraryVolumeContribution(
          library: _lib(id: 'a', root: r'C:\Comics\A', name: 'Alpha'),
          resourceTotalSizeKnown: 100,
          volume: cDrive,
        ),
        LibraryVolumeContribution(
          library: _lib(id: 'b', root: r'C:\Comics\B', name: 'Beta'),
          resourceTotalSizeKnown: 200,
          resourceTotalSizeUnknownCount: 2,
          volume: cDrive,
        ),
      ],
    );

    expect(bars, hasLength(1));
    expect(bars.single.volumeKey, 'C:');
    expect(bars.single.libraries, hasLength(2));
    expect(
      bars.single.libraries.map((library) => library.resourceTotalSizeKnown),
      [100, 200],
    );
    expect(bars.single.usedBytes, 600);
    expect(bars.single.libraries.map((library) => library.libraryId), [
      'a',
      'b',
    ]);
    expect(
      bars.single.libraries.map(
        (library) => library.resourceTotalSizeUnknownCount,
      ),
      [0, 2],
    );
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
    final List<VolumeStorageBar> bars = groupVolumeStorageBars(
      <LibraryVolumeContribution>[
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
      ],
    );

    expect(bars.map((VolumeStorageBar bar) => bar.volumeKey), <String>[
      'C:',
      'D:',
    ]);
    expect(bars.first.libraries.single.displayName, 'Alpha');
    expect(bars.last.libraries.single.displayName, 'Beta');
  });
  for (final capacity in [
    (total: 1000, available: 400, used: 600),
    (total: 1000, available: 1000, used: 0),
    (total: 1000, available: 0, used: 1000),
    (total: 0, available: 0, used: null),
    (total: -1, available: 0, used: null),
    (total: 1000, available: -1, used: null),
    (total: 1000, available: 1001, used: null),
  ]) {
    test(
      'system volume usage validates capacity independently of resource sizes: $capacity',
      () {
        final volume = VolumeStorageBar(
          volumeKey: 'D:',
          totalBytes: capacity.total,
          availableBytes: capacity.available,
          libraries: const [
            LibraryStorageSummary(
              libraryId: 'a',
              displayName: 'Archive',
              resourceTotalSizeKnown: 99999,
              resourceTotalSizeUnknownCount: 3,
            ),
          ],
        );
        expect(volume.usedBytes, capacity.used);
        expect(volume.hasValidCapacity, capacity.used != null);
        if (capacity.used != null) {
          expect(volume.usedBytes! + volume.availableBytes, volume.totalBytes);
        }
        expect(volume.libraries.single.resourceTotalSizeKnown, 99999);
        expect(volume.libraries.single.resourceTotalSizeUnknownCount, 3);
      },
    );
  }
}
