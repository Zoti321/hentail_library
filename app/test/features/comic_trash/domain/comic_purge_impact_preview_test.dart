import 'package:hentai_library/features/comic/public/comic.dart';
import 'package:hentai_library/features/comic_trash/domain/comic_purge_strategy.dart';
import 'package:hentai_library/features/comic_trash/domain/trashed_comic.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:test/test.dart';

TrashedComic _trashed(
  String id, {
  bool remote = false,
  int resourceSize = 1024,
  String? path,
}) {
  final DateTime t = DateTime.utc(2026, 11, 28);
  return (
    comic: Comic.restore(
      comicId: id,
      path: path ?? '/lib/$id.cbz',
      resourceType: ResourceType.cbz,
      resourceSize: resourceSize,
      createdAt: t,
      lastUpdatedAt: t,
      title: id,
      pageCount: 1,
    ),
    deletedAt: t,
    libraryName: remote ? 'Remote' : 'Local',
    isRemote: remote,
  );
}

void main() {
  group('buildPurgeImpactPreview', () {
    test('aggregates local size and samples paths', () {
      final PurgeImpactPreview preview = buildPurgeImpactPreview(<TrashedComic>[
        _trashed('a', resourceSize: 2048),
        _trashed('b', resourceSize: 0),
        _trashed('c', remote: true, resourceSize: 9999),
      ]);

      expect(preview.counts, (local: 2, remote: 1));
      expect(preview.localBytesKnown, 2048);
      expect(preview.localUnknownSizeCount, 1);
      expect(preview.samplePaths, <String>[
        '/lib/a.cbz',
        '/lib/b.cbz',
        '/lib/c.cbz',
      ]);
      expect(preview.affectedTotal, 3);
      expect(preview.pathsTruncated, isFalse);
      expect(preview.sizeFromPartialLoad, isFalse);
      expect(preview.hasLocalDiskImpact, isTrue);
    });

    test('truncates path samples and honors counts override', () {
      final List<TrashedComic> loaded = <TrashedComic>[
        for (int i = 0; i < 3; i++) _trashed('i$i', resourceSize: 100),
      ];

      final PurgeImpactPreview preview = buildPurgeImpactPreview(
        loaded,
        counts: (local: 10, remote: 2),
        affectedTotal: 12,
        pathSampleLimit: 2,
      );

      expect(preview.counts, (local: 10, remote: 2));
      expect(preview.samplePaths, <String>['/lib/i0.cbz', '/lib/i1.cbz']);
      expect(preview.affectedTotal, 12);
      expect(preview.pathsTruncated, isTrue);
      expect(preview.sizeFromPartialLoad, isTrue);
      expect(preview.localBytesKnown, 300);
    });

    test('remote-only has no local disk impact', () {
      final PurgeImpactPreview preview = buildPurgeImpactPreview(<TrashedComic>[
        _trashed('r1', remote: true),
        _trashed('r2', remote: true),
      ]);

      expect(preview.hasLocalDiskImpact, isFalse);
      expect(preview.localBytesKnown, 0);
      expect(preview.localUnknownSizeCount, 0);
    });
  });
}
