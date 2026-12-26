import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/shared/domain/library/library_age_restriction_filter.dart';
import 'package:eromi/shared/presentation/providers/catalog_state_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/comic_metadata/public.dart';
import 'package:eromi/l10n/app_localizations_zh.dart';
import 'package:eromi/shared/application/contracts/app_navigator.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';

import '../../../../../support/pump_app.dart';

class _FakeChipCatalog implements ChipCatalogRepository {
  @override
  Future<List<ChipCatalog>> listCatalogs() async => const [
    ChipCatalog(id: 3, name: 'Tags', semantic: 'Tag'),
    ChipCatalog(id: 4, name: 'Style', visible: false),
  ];
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async => [
    for (final (id, category, name) in [
      (8, 4, 'Ink'),
      (9, 3, 'Ink'),
      (10, 3, 'Color'),
    ])
      MetadataChip.fromJson({
        'id': id,
        'catalog_id': category,
        'name': name,
        'description': 'description $id',
        'aliases': [
          {'name': 'alias-$id'},
        ],
        'comic_ids': ifUsed(id),
        'artwork_ids': <String>[],
      }),
  ];
  @override
  Future<Map<int, int>> ownerChips(
    String kind,
    String id, {
    required bool showR18,
  }) async => {8: 3, 9: 2, 10: 1};
  final writes = <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> previewCatalog(
    ChipCatalog catalog,
  ) async => [
    {
      'owner_kind': 'Comic',
      'owner_id': 'c1',
      'catalog_id': 3,
      'chip_ids': [9, 10],
    },
  ];
  @override
  Future<void> updateCatalog(
    ChipCatalog catalog, {
    List<Map<String, dynamic>> singles = const [],
  }) async {
    writes.addAll(singles);
  }

  @override
  Future<Map<String, dynamic>> previewOperation(
    Map<String, dynamic> change,
  ) async => {
    'identity_changes': [
      {'old_id': 8, 'new_id': 9, 'target_catalog_id': 3},
    ],
    'affected_comic_ids': ['c1'],
    'affected_artwork_ids': <Object?>[],
    'description_conflicts': [
      {
        'source_id': 8,
        'target_id': 9,
        'source_description': 'First',
        'target_description': 'Second',
      },
    ],
    'single_conflicts': <Object?>[],
  };
  @override
  Future<Map<String, dynamic>> applyOperation(
    Map<String, dynamic> change, {
    required bool confirmed,
    List<Map<String, dynamic>> descriptions = const [],
    List<Map<String, dynamic>> singles = const [],
  }) async {
    writes.addAll(descriptions);
    return {};
  }

  List<String> ifUsed(int id) => id == 9 ? ['c1', 'c2'] : [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Navigator implements AppNavigator {
  String? destination;
  @override
  void goLibrary(String libraryId) {
    destination = libraryId;
  }

  @override
  void pushMetadata({String? tab}) {
    destination = tab;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openManager(WidgetTester tester, _FakeChipCatalog repo) async {
  await pumpApp(
    tester,
    overrides: [
      chipCatalogRepoProvider.overrideWithValue(repo),
      appNavigatorProvider.overrideWithValue(_Navigator()),
    ],
    home: const Scaffold(body: MetadataManagementPage()),
  );
  await tester.pumpAndSettle();
}

class _LongCatalog extends _FakeChipCatalog {
  @override
  Future<List<ChipCatalog>> listCatalogs() async => const [
    ChipCatalog(id: 3, name: 'Tags'),
    ChipCatalog(id: 4, name: 'Empty'),
  ];
  @override
  Future<Map<int, int>> ownerChips(
    String kind,
    String id, {
    required bool showR18,
  }) async => {for (var index = 1; index <= 9; index++) index: 1};
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async => [
    for (var index = 1; index <= 9; index++)
      MetadataChip.fromJson({
        'id': index,
        'catalog_id': 3,
        'name': 'Entry $index',
        'description': '',
        'aliases': <dynamic>[],
        'comic_ids': <String>[],
        'artwork_ids': <String>[],
      }),
  ];
}

void main() {
  testWidgets(
    'details collapse long catalogs and offer copy and image set filtering',
    (tester) async {
      final nav = _Navigator();
      Object? filter;
      Object? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = call.arguments;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpApp(
        tester,
        overrides: [
          chipCatalogRepoProvider.overrideWithValue(_LongCatalog()),
          appNavigatorProvider.overrideWithValue(nav),
          libraryRevisionStateProvider.overrideWithValue(
            const LibraryRevisionState(),
          ),
          applyChipBrowseFilterProvider.overrideWithValue(({
            required libraryId,
            required catalogId,
            required chipId,
            required imageSet,
          }) async {
            filter = (libraryId, catalogId, chipId, imageSet);
          }),
        ],
        home: const Scaffold(
          body: OwnerChipRows(
            kind: 'Artwork',
            ownerId: 'work',
            libraryId: 'lib',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Empty'), findsNothing);
      final last = find.text('Entry 9');
      expect(last, findsNothing);
      await tester.tap(find.text(AppLocalizationsZh().imageSetFacetMore(1)));
      await tester.pumpAndSettle();
      await tester.longPress(last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.copy));
      await tester.pumpAndSettle();
      expect(copied, {'text': 'Entry 9'});
      await tester.tap(
        last,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.filter_alt_outlined));
      await tester.pumpAndSettle();
      expect(filter, ('lib', 3, 9, true));
      expect(nav.destination, 'lib');
    },
  );
  testWidgets(
    'search aliases across hidden and visible catalogs and filter unused labels',
    (tester) async {
      await _openManager(tester, _FakeChipCatalog());
      expect(find.text('Ink'), findsNWidgets(2));
      await tester.enterText(find.byType(EditableText).first, 'alias-8');
      await tester.pumpAndSettle();
      expect(find.text('Ink'), findsOneWidget);
      expect(find.textContaining('Style'), findsWidgets);
      await tester.enterText(find.byType(EditableText).first, '');
      await tester.tap(find.text(AppLocalizationsZh().chipUnused));
      await tester.pumpAndSettle();
      expect(find.text('Ink'), findsOneWidget);
      expect(find.text('Color'), findsOneWidget);
    },
  );

  testWidgets(
    'author shows visible categories with counts and opens the stable label',
    (tester) async {
      final nav = _Navigator();
      await pumpApp(
        tester,
        overrides: [
          chipCatalogRepoProvider.overrideWithValue(_FakeChipCatalog()),
          appNavigatorProvider.overrideWithValue(nav),
          libraryRevisionStateProvider.overrideWithValue(
            const LibraryRevisionState(),
          ),
          libraryComicAgeRestrictionStateProvider.overrideWithValue(
            LibraryAgeRestrictionFilter.allAges,
          ),
        ],
        home: const Scaffold(
          body: OwnerChipRows(kind: 'Author', ownerId: '123'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Style'), findsNothing);
      expect(find.text('Tags'), findsOneWidget);
      await tester.tap(find.text('Ink 2'));
      expect(nav.destination, 'chip-9');
    },
  );
  final l = AppLocalizationsZh();
  testWidgets(
    'single selection requires choosing which label to keep and cancellation never writes',
    (tester) async {
      final repo = _FakeChipCatalog();
      await _openManager(tester, repo);
      await tester.tap(find.byTooltip(l.chipCatalogs));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tags').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.chipSingle));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.commonSave));
      await tester.pumpAndSettle();
      expect(find.textContaining('c1'), findsOneWidget);
      await tester.tap(find.text(l.commonCancel).last);
      await tester.pumpAndSettle();
      expect(repo.writes, isEmpty);
    },
  );
  testWidgets(
    'moving onto a matching name needs an explicit description decision',
    (tester) async {
      final repo = _FakeChipCatalog();
      await _openManager(tester, repo);
      await tester.longPress(find.text('Ink').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(l.chipMove));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tags').last);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(repo.writes, isEmpty);
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.commonConfirm));
      await tester.pumpAndSettle();
      expect(repo.writes.single, {
        'source_id': 8,
        'target_id': 9,
        'description': 'Second',
      });
    },
  );
}
