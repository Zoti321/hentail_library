import 'package:eromi/features/library_admin/public.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/comic_metadata/public.dart';
import 'package:eromi/l10n/app_localizations_zh.dart';

import '../../support/pump_app.dart';

class _Dictionary implements ChipCatalogRepository {
  @override
  Future<List<ChipCatalog>> listCatalogs() async => const [
    ChipCatalog(id: 4, name: 'Style'),
    ChipCatalog(id: 5, name: 'Private', visible: false),
  ];
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async => [
    MetadataChip.fromJson({
      'id': 42,
      'catalog_id': 4,
      'name': 'Ink',
      'description': '',
      'aliases': [
        {'name': 'water'},
      ],
      'comic_ids': <Object?>[],
      'artwork_ids': <Object?>[],
    }),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('editing migrated exclusions preserves included tags', (
    tester,
  ) async {
    var value = const ChipBrowse(
      filters: [
        ChipCondition(4, ChipMode.any, {41}),
        ChipCondition(4, ChipMode.exclude, {42}),
      ],
    );
    await pumpApp(
      tester,
      overrides: [
        libraryRevisionStateProvider.overrideWithValue(
          const LibraryRevisionState(),
        ),
        chipCatalogRepoProvider.overrideWithValue(_Dictionary()),
      ],
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, set) => ChipBrowsePanel(
              value: value,
              onChanged: (next) => set(() => value = next),
              fallback: const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Style'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppLocalizationsZh().chipFilterExclude));
    await tester.pumpAndSettle();
    expect(value.filters, hasLength(2));
    await tester.tap(find.text('Ink'));
    await tester.pumpAndSettle();
    expect(value.filters.single, const ChipCondition(4, ChipMode.any, {41}));
  });
  testWidgets(
    'identify aliases by catalog, change mode and group without resetting filters',
    (tester) async {
      final l = AppLocalizationsZh();
      var value = const ChipBrowse();
      await pumpApp(
        tester,
        overrides: [
          libraryRevisionStateProvider.overrideWithValue(
            const LibraryRevisionState(),
          ),
          chipCatalogRepoProvider.overrideWithValue(_Dictionary()),
        ],
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, set) => ChipBrowsePanel(
                value: value,
                onChanged: (v) => set(() => value = v),
                fallback: const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Private'), findsNothing);
      await tester.tap(find.text('Style'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'water');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ink'));
      await tester.pumpAndSettle();
      expect(value.filters.single.ids, {42});
      await tester.tap(find.text(l.chipFilterExclude));
      await tester.pumpAndSettle();
      expect(value.filters.single.mode, ChipMode.exclude);
      await tester.tap(find.text(l.chipFilterGroup));
      await tester.pumpAndSettle();
      expect(value.groupCatalogId, 4);
      expect(value.filters.single.ids, {42});
      await tester.tap(find.text(l.chipFilterUnassigned));
      await tester.pumpAndSettle();
      expect(value.filters.single.mode, ChipMode.unassigned);
      expect(value.filters.single.ids, isEmpty);
    },
  );
}
