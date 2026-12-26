import 'package:eromi/l10n/app_localizations_zh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:eromi/features/comic/presentation/views/bulk_edit/chip_batch_editor.dart';

import '../../../../../support/pump_localized_app.dart';

import 'package:eromi/features/comic/presentation/views/bulk_edit/chip_draft.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';

ComicChipSelection _selection() => ComicChipSelection([
  for (int n = 1; n <= 8; n++)
    ComicChipSnapshot.fromJson({
      'comic_id': 'c$n',
      'author_ids': <int>[],
      'catalogs': [
        {
          'catalog_id': 3,
          'chip_ids': [
            if (n <= 5) 1,
            if ([1, 7, 8].contains(n)) 2,
          ],
          'locked': false,
        },
      ],
      'content_rating': 'safe',
      'languages': <String>[],
      'description': 'old',
      'published_at': 1,
      'scalar_locks': <String, bool>{},
    }),
]);

ChipBatchData _batchData() => ChipBatchData(
  baseline: _selection(),
  titles: {for (int i = 1; i <= 8; i++) 'c$i': 'Book $i'},
  catalogs: const [
    ChipCatalog(id: 3, name: 'Topic'),
    ChipCatalog(id: 4, name: 'Status', singleSelect: true),
  ],
  authors: const {},
  chips: [
    for (final id in [1, 2])
      MetadataChip.fromJson({
        'id': id,
        'catalog_id': 3,
        'name': id == 1 ? 'Campus' : 'Pending',
        'aliases': <dynamic>[],
        'description': '',
        'comic_ids': <String>[],
        'artwork_ids': <String>[],
      }),
  ],
);

void main() {
  testWidgets(
    'mobile toolbar undoes and redoes a pure addition without confirmation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final labels = AppLocalizationsZh();
      final saved = <String>[];
      bool? approved;
      await pumpLocalizedApp(
        tester,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => ChipBatchEditor(
                    data: _batchData(),
                    preview: (changes) async => ComicChipPreview.fromJson({
                      'changes': <dynamic>[],
                      'unchanged': 5,
                    }),
                    save: (changes, confirmed) async {
                      approved = confirmed;
                      saved.addAll(changes.map((item) => item.comicId));
                    },
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.text('Status'));
      await tester.pumpAndSettle();
      expect(find.text(labels.chipEditUnset), findsOneWidget);
      expect(find.text('8/8'), findsOneWidget);
      await tester.tap(find.text('Topic'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.chipEditFill(3)));
      await tester.pumpAndSettle();
      expect(find.text('8/8'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.undo));
      await tester.pumpAndSettle();
      expect(find.text('5/8'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.redo));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.commonSave));
      await tester.pumpAndSettle();
      expect(saved, ['c6', 'c7', 'c8']);
      expect(approved, isFalse);
    },
  );
  testWidgets(
    'desktop coverage, shortcuts and destructive preview preserve the draft',
    (tester) async {
      tester.view.physicalSize = const Size(1150, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final data = _batchData();
      final saved = <List<ComicChipDraft>>[];
      await pumpLocalizedApp(
        tester,
        home: ChipBatchEditor(
          data: data,
          preview: (drafts) async => ComicChipPreview.fromJson({
            'changes': [
              for (final draft in drafts)
                {
                  'before': data.baseline.comics
                      .firstWhere((c) => c.comicId == draft.comicId)
                      .toJson(),
                  'after': {
                    ...data.baseline.comics
                        .firstWhere((c) => c.comicId == draft.comicId)
                        .toJson(),
                    'catalogs': [
                      {
                        'catalog_id': 3,
                        'locked': true,
                        'chip_ids': [1],
                      },
                    ],
                  },
                  'catalogs': <dynamic>[],
                  'added_author_ids': <int>[],
                  'removed_author_ids': <int>[],
                  'requires_confirmation': true,
                },
            ],
            'unchanged': 4,
          }),
          save: (drafts, confirmed) async {
            saved.add(drafts);
          },
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).first);
        await tester.pumpAndSettle();
      }

      await tap('Topic');
      await tap('5/8');
      await tap('Book 6');
      expect(find.text('6/8'), findsOneWidget);
      for (final key in [LogicalKeyboardKey.keyZ, LogicalKeyboardKey.keyY]) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(
          find.text(key == LogicalKeyboardKey.keyZ ? '5/8' : '6/8'),
          findsOneWidget,
        );
      }
      await tap('6/8');
      await tap('补齐 2 本');
      await tester.tap(find.text('移除').last);
      await tester.pumpAndSettle();
      expect(find.text('修改 4 本 · 不变 4 本'), findsOneWidget);
      await tap('保存');
      expect(find.text('Book 1'), findsOneWidget);
      expect(find.text('Book 2'), findsNothing);
      await tap('取消');
      expect(saved, isEmpty);
      expect(find.text('8/8'), findsOneWidget);
    },
  );
  test('selection history retains only net changes across fields', () {
    final draft = ChipDraft(_selection());
    const field = ChipField.catalog(3);
    expect(draft.count(field, 1), 5);
    draft.toggle(field, 1, true, comic: 'c6');
    expect(draft.count(field, 1), 6);
    draft.undo();
    expect(draft.changes, isEmpty);
    draft.redo();
    expect(draft.count(field, 1), 6);
    draft.toggle(field, 1, true);
    draft.toggle(field, 2, false);
    expect(draft.changes.map((d) => d.comicId), ['c1', 'c6', 'c7', 'c8']);
    draft.replace(ChipField.date, {});
    draft.replace(ChipField.description, {});
    draft.revert(field);
    expect(
      draft.changes.every(
        (d) => d.clearPublishedAt && d.description == '' && d.catalogs.isEmpty,
      ),
      isTrue,
    );
    draft.undo();
    draft.revert(ChipField.description);
    expect(draft.canRedo, isFalse);
    draft.revert(ChipField.date);
    draft.revert(field, value: 2);
    expect(draft.changes.map((d) => d.comicId), ['c6', 'c7', 'c8']);
    draft.revert(field, value: 1);
    expect(draft.changes, isEmpty);
  });
}
