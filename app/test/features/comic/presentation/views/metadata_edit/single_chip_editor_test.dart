import 'package:eromi/features/comic/presentation/views/metadata_edit/single_chip_editor.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/pump_localized_app.dart';

class _Repository extends Fake implements ChipCatalogRepository {
  final writes = <ComicChipDraft>[];
  final names = ['水彩', '钢笔'];
  @override
  Future<String> selectionLibraryId(String id) async => 'L';
  @override
  Future<ComicChipSelection> readSelection(
    String libraryId,
    List<String> ids,
  ) async => ComicChipSelection([
    ComicChipSnapshot.fromJson({
      'comic_id': 'A',
      'author_ids': <int>[],
      'catalogs': [
        {'catalog_id': 8, 'chip_ids': <int>[], 'locked': false},
      ],
      'languages': <String>[],
      'content_rating': 'safe',
      'scalar_locks': <String, bool>{},
    }),
  ]);
  @override
  Future<List<ChipCatalog>> listCatalogs() async => const [
    ChipCatalog(id: 7, name: 'hidden', visible: false),
    ChipCatalog(id: 8, name: '画风'),
  ];
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async => [
    for (final (id, name) in names.indexed)
      MetadataChip.fromJson({
        'id': id + 1,
        'catalog_id': 8,
        'name': name,
        'description': '',
        'aliases': [
          if (id == 0) {'name': 'watercolor'},
        ],
        'comic_ids': <String>[],
        'artwork_ids': <String>[],
      }),
  ];
  @override
  Future<ComicChipPreview> applyDrafts(
    String libraryId,
    ComicChipSelection baseline,
    List<ComicChipDraft> drafts, {
    required bool confirmed,
  }) async {
    writes.addAll(drafts);
    return ComicChipPreview.fromJson({'changes': <dynamic>[], 'unchanged': 0});
  }
}

void main() {
  testWidgets(
    'hidden catalogs stay hidden and pasted aliases require explicit choice',
    (tester) async {
      final repo = _Repository(), session = SingleChipSession('A', () => repo);
      await pumpLocalizedApp(
        tester,
        wrapProviderScope: true,
        home: Scaffold(
          body: SingleChipEditor(
            session: session,
            scope: (
              comicId: 'A',
              title: 'test',
              resourcePath: 'a',
              seriesId: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('hidden'), findsNothing);
      await tester.tap(find.text('画风'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sc');
      await tester.pumpAndSettle();
      expect(find.text('水彩'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'watercolor，钢笔');
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('使用已有标签'));
      await tester.pumpAndSettle();
      expect(repo.writes, isEmpty);
      await session.save();
      expect(repo.writes.single.catalogs, {
        8: [1, 2],
      });
    },
  );
}
