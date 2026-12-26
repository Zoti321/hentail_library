import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/infrastructure/repositories/chip_catalog_repository_impl.dart';

Map<String, dynamic> _initial(int n) => {
  'comic_id': 'c$n',
  'author_ids': <int>[],
  'catalogs': [
    for (var c = 1; c <= 3; c++)
      {
        'catalog_id': c,
        'locked': false,
        'chip_ids': c == 3
            ? [
                if (n <= 5) 1,
                if ([1, 7, 8].contains(n)) 2,
              ]
            : <int>[],
      },
  ],
  'content_rating': 'unknown',
  'languages': <String>[],
  'description': null,
  'published_at': null,
  'scalar_locks': {
    for (final key in [
      'title',
      'description',
      'published_at',
      'content_rating',
      'authors',
      'tags',
      'languages',
      'parodies',
      'characters',
    ])
      key: false,
  },
};

void main() {
  test(
    'Core eight-Comic fixture maps four net changes through repository',
    () async {
      final fixture = jsonDecode(
        File('../core/tests/fixtures/chip_eight_preview.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final requests = <Map<String, dynamic>>[];
      final repository = ChipCatalogRepositoryImpl(
        transport: (request) async {
          final envelope = jsonDecode(request) as Map<String, dynamic>;
          expect(envelope['version'], 1);
          final data = envelope['request'] as Map<String, dynamic>;
          requests.add(data);
          return jsonEncode({
            'version': 1,
            'result': data['operation'] == 'ReadSelection'
                ? [for (var n = 1; n <= 8; n++) _initial(n)]
                : fixture,
          });
        },
      );
      final selection = await repository.readSelection('library', [
        for (var n = 1; n <= 8; n++) 'c$n',
      ]);
      expect(selection.coverage(3, 1), 5);
      expect(selection.coverage(3, 2), 3);
      expect(selection.chipStates(3, 1)['c6'], false);
      expect(selection.distribution(1), {null: 8});
      final drafts = [
        for (var n = 1; n <= 8; n++)
          ComicChipDraft(
            comicId: 'c$n',
            catalogs: const {
              3: [1],
            },
          ),
      ];
      final preview = await repository.previewDrafts(
        'library',
        selection,
        drafts,
      );
      expect(preview.affectedCount, 4);
      expect(preview.unchanged, 4);
      expect(preview.changes.map((d) => d.before.comicId), [
        'c1',
        'c6',
        'c7',
        'c8',
      ]);
      expect(preview.requiresConfirmation, true);
      expect(preview.changes.first.catalogs.single['removed'], [2]);
      expect(preview.changes.first.after.scalarLocks['tags'], true);
      final saved = await repository.applyDrafts(
        'library',
        selection,
        drafts,
        confirmed: true,
      );
      expect(saved.affectedCount, 4);
      expect(requests.last['confirmed'], true);
      expect(requests.last['baseline'], [
        for (var n = 1; n <= 8; n++) _initial(n),
      ]);
      expect(requests.last['drafts'], drafts.map((d) => d.toJson()).toList());
    },
  );

  test('omission clear and zero date survive JSON round trips', () {
    const omitted = ComicChipDraft(comicId: 'c1');
    const clear = ComicChipDraft(
      comicId: 'c2',
      catalogs: {3: []},
      authorIds: [],
      description: '',
      clearPublishedAt: true,
    );
    const epoch = ComicChipDraft(comicId: 'c3', publishedAt: 0);
    final a = jsonDecode(jsonEncode(omitted.toJson())) as Map<String, dynamic>;
    final b = jsonDecode(jsonEncode(clear.toJson())) as Map<String, dynamic>;
    final c = jsonDecode(jsonEncode(epoch.toJson())) as Map<String, dynamic>;
    expect(a.containsKey('description'), false);
    expect(a.containsKey('author_ids'), false);
    expect(a.containsKey('published_at'), false);
    expect(b['description'], '');
    expect(b['author_ids'], isEmpty);
    expect(b['published_at'], 'Clear');
    expect(c['published_at'], {'Set': 0});
  });

  test(
    'single-value distribution and stable IDs preserve catalog boundaries',
    () {
      final a = _initial(6);
      final b = _initial(7);
      final selection = ComicChipSelection([
        ComicChipSnapshot.fromJson(a),
        ComicChipSnapshot.fromJson(b),
      ]);
      expect(selection.distribution(3), {null: 1, 2: 1});
      expect(selection.coverage(1, 2), 0);
      final catalog = ChipCatalog.fromJson(
        const ChipCatalog(
          id: 9,
          name: 'Style',
          singleSelect: true,
          visible: false,
        ).toJson(),
      );
      expect(catalog.id, 9);
      expect(catalog.singleSelect, true);
      expect(catalog.visible, false);
    },
  );
}
