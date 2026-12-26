import 'package:eromi/features/comic_metadata/public.dart'
    show
        ChipCatalogRepository,
        ChipCatalog,
        MetadataChip,
        chipCatalogRepoProvider;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eromi/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:eromi/features/image_set_library/application/reorganize_image_set_artwork_use_case.dart';
import 'package:eromi/features/image_set_library/domain/image_set.dart';
import 'package:eromi/features/image_set_library/domain/image_set_artwork.dart';
import 'package:eromi/features/image_set_library/domain/image_set_image.dart';
import 'package:eromi/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:eromi/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:eromi/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_facet_dictionary_providers.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_artwork_detail_page.dart';
import 'package:eromi/features/library_admin/public.dart';
import 'package:eromi/shared/domain/events/events.dart';
import 'package:eromi/shared/domain/models/enums.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

const ImageSet _alpha = ImageSet(
  imageSetId: 'a',
  libraryId: 'img-1',
  relativePath: 'alpha',
  name: 'alpha',
  isRoot: false,
);

const ImageSetImage _image1 = ImageSetImage(
  imageSetImageId: 'i1',
  imageSetId: 'a',
  libraryId: 'img-1',
  carrierRelativePath: 'alpha/1.jpg',
  memberPath: '',
  carrierKind: 'loose',
  name: '1.jpg',
);

const ImageSetImage _image2 = ImageSetImage(
  imageSetImageId: 'i2',
  imageSetId: 'a',
  libraryId: 'img-1',
  carrierRelativePath: 'alpha/2.jpg',
  memberPath: '',
  carrierKind: 'loose',
  name: '2.jpg',
);

final Uint8List _png1x1 = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x02, 0x00, 0x00, 0x00, 0x90, 0x77, 0x53, 0xDE, 0x00, 0x00, 0x00,
  0x0C, 0x49, 0x44, 0x41, 0x54, 0x08, 0xD7, 0x63, 0xF8, 0xCF, 0xC0, 0x00,
  0x00, 0x00, 0x03, 0x00, 0x01, 0x00, 0x05, 0xFE, 0xD4, 0xEF, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

/// 记录 Artwork 写入调用的内存 port。
class _ArtworkCatalog extends Fake implements ChipCatalogRepository {
  final writes = <Map<int, List<int>>>[];
  @override
  Future<List<ChipCatalog>> listCatalogs() async => const [
    ChipCatalog(id: 4, name: 'Style', singleSelect: true),
    ChipCatalog(id: 5, name: 'Hidden', visible: false),
  ];
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async => [
    for (final (id, label) in [(11, 'Ink'), (12, 'Pastel')])
      MetadataChip.fromJson({
        'id': id,
        'catalog_id': 4,
        'name': label,
        'description': '',
        'aliases': <Object?>[],
        'comic_ids': <String>[],
        'artwork_ids': <String>[],
      }),
  ];
  @override
  Future<Map<int, int>> ownerChips(
    String kind,
    String id, {
    required bool showR18,
  }) async => {11: 1};
  @override
  Future<void> updateArtwork(
    String libraryId,
    String artworkId,
    Map<int, List<int>> catalogs,
  ) async {
    expect(libraryId, 'img-1');
    expect(artworkId, 'w1');
    writes.add(catalogs);
  }
}

class _RecordingPort implements ImageSetArtworkPort {
  final List<String> titles = <String>[];
  final List<List<String>> linkWrites = <List<String>>[];
  final List<ImageSetArtworkFacets> facetWrites = <ImageSetArtworkFacets>[];
  final List<String> splits = <String>[];
  final List<String> moves = <String>[];

  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async => titles.add('$artworkId:$title');

  @override
  Future<void> updateArtworkLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  }) async => linkWrites.add(urls);

  @override
  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) async => facetWrites.add(facets);

  @override
  Future<List<ImageSetArtwork>> listArtworks({
    required String libraryId,
    required String imageSetId,
  }) => throw UnimplementedError();

  @override
  Future<int> countTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) => throw UnimplementedError();

  @override
  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) => throw UnimplementedError();

  @override
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async {}

  @override
  Future<String> splitArtwork({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {
    splits.add('$artworkId:${pageImageIds.join(',')}');
    return 'split-$artworkId';
  }

  @override
  Future<void> moveArtworkPages({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
  }) async =>
      moves.add('$fromArtworkId->$toArtworkId:${pageImageIds.join(',')}');

  @override
  Future<List<TrashedArtworkEntry>> listTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) async => const <TrashedArtworkEntry>[];

  @override
  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<ImageSetArtworkFacets> getArtworkFacets({
    required String libraryId,
    required String artworkId,
  }) => throw UnimplementedError();
}

class _NoopPublisher implements DomainEventPublisher {
  @override
  void publish(DomainEvent event) {}
}

const ImageSetArtwork _work = ImageSetArtwork(
  artworkId: 'w1',
  title: 'Work One',
  pageImageIds: <String>['i1', 'i2'],
  links: <String>['https://example.com/a'],
);

List<Override> _overrides(
  _RecordingPort port, {
  ImageSetArtwork artwork = _work,
  List<ImageSetArtwork> others = const <ImageSetArtwork>[],
  ImageSetArtworkFacets facets = const ImageSetArtworkFacets(
    tags: <String>['tag-a'],
  ),
}) => <Override>[
  libraryRevisionStateProvider.overrideWithValue(const LibraryRevisionState()),
  imageSetArtworksProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => <ImageSetArtwork>[
      artwork,
      ...others,
    ],
  ),
  imageSetImagesQueryProvider.overrideWithValue(
    (String libraryId, String imageSetId) async => <ImageSetImage>[
      _image1,
      _image2,
    ],
  ),
  imageSetArtworkFacetsProvider.overrideWith(
    (Ref ref, ImageSetArtworkKey key) async => facets,
  ),
  imageSetFacetDictionaryProvider.overrideWith(
    (Ref ref, ImageSetNamedFacetKind kind) async => const <String>[],
  ),
  imageSetEditArtworkProvider.overrideWith(
    (Ref ref) => EditImageSetArtworkUseCase(port, _NoopPublisher()),
  ),
  imageSetReorganizeArtworkProvider.overrideWith(
    (Ref ref) => ReorganizeImageSetArtworkUseCase(port, _NoopPublisher()),
  ),
  imageSetPageBytesQueryProvider.overrideWithValue(
    (String libraryId, ImageSetImage image) async => _png1x1,
  ),
  imageSetEnsureCoverQueryProvider.overrideWithValue(
    ({
      required String libraryId,
      required String imageSetId,
      required ThumbnailPriority priority,
    }) async => _png1x1,
  ),
  imageSetFindCoverQueryProvider.overrideWithValue(
    (String imageSetId) async => _png1x1,
  ),
  imageSetEnsureImageThumbQueryProvider.overrideWithValue(
    ({
      required String libraryId,
      required String imageSetImageId,
      required ThumbnailPriority priority,
    }) async => _png1x1,
  ),
  imageSetFindImageThumbQueryProvider.overrideWithValue(
    (String imageSetImageId) async => _png1x1,
  ),
  imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
    () => const Stream<ImageSetImageThumbEvent>.empty(),
  ),
  imageSetReaderEntryCommandProvider.overrideWithValue(
    (ImageSetReaderEntry _) {},
  ),
];

Future<void> _pump(
  WidgetTester tester, {
  required List<Override> overrides,
  Size size = const Size(1200, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await pumpLocalizedApp(
    tester,
    overrides: overrides,
    home: const ImageSetArtworkDetailPage(
      libraryId: 'img-1',
      imageSet: _alpha,
      artworkId: 'w1',
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openEdit(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('artworkDetailEdit')));
  await tester.pumpAndSettle();
}

Future<void> _openManage(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('artworkDetailManagePages')));
  await tester.pumpAndSettle();
}

Future<void> _confirmSave(WidgetTester tester) async {
  await tester.tap(find.text('保存').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'wide viewport lays out two columns with page grid on the right',
    (WidgetTester tester) async {
      await _pump(tester, overrides: _overrides(_RecordingPort()));

      expect(find.byKey(const Key('artworkDetailRightColumn')), findsOneWidget);
      expect(find.byKey(const Key('artworkDetailSingleColumn')), findsNothing);
      expect(find.byKey(const Key('artworkDetailPageGrid')), findsOneWidget);
      expect(find.byKey(const Key('artworkDetailTitleField')), findsNothing);
      expect(find.byKey(const Key('artworkDetailRead')), findsOneWidget);
    },
  );

  testWidgets('narrow viewport collapses to a single column', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      overrides: _overrides(_RecordingPort()),
      size: const Size(480, 900),
    );

    expect(find.byKey(const Key('artworkDetailSingleColumn')), findsOneWidget);
    expect(find.byKey(const Key('artworkDetailRightColumn')), findsNothing);
    expect(
      find.byKey(const Key('artworkDetailPageGrid'), skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('browse page shows readonly title and no inline form fields', (
    WidgetTester tester,
  ) async {
    await _pump(tester, overrides: _overrides(_RecordingPort()));

    expect(find.byKey(const Key('artworkDetailTitle')), findsOneWidget);
    expect(find.text('Work One'), findsOneWidget);
    expect(
      find.byKey(const Key('artworkDetailMetadataReadonly')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('artworkDetailTitleField')), findsNothing);
    expect(find.byKey(const Key('artworkDetailLinkField')), findsNothing);
  });

  testWidgets('title save writes trimmed title through Artwork port', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await _pump(tester, overrides: _overrides(port));
    await _openEdit(tester);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('artworkDetailTitleField')),
        matching: find.byType(EditableText),
      ),
      '  Renamed  ',
    );
    await tester.pump();
    await _confirmSave(tester);

    expect(port.titles, <String>['w1:Renamed']);
  });

  testWidgets('empty title shows validation error and does not write', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await _pump(tester, overrides: _overrides(port));
    await _openEdit(tester);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('artworkDetailTitleField')),
        matching: find.byType(EditableText),
      ),
      '   ',
    );
    await tester.pump();
    await _confirmSave(tester);

    expect(find.text('标题不能为空'), findsOneWidget);
    expect(port.titles, isEmpty);
  });

  testWidgets('invalid link URL is rejected with message and not added', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await _pump(tester, overrides: _overrides(port));
    await _openEdit(tester);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('artworkDetailLinkField')),
        matching: find.byType(EditableText),
      ),
      'ftp://nope',
    );
    await tester.tap(find.byKey(const Key('artworkDetailAddLink')));
    await tester.pump();

    expect(find.text('链接格式无效，需以 http:// 或 https:// 开头'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('artworkLinkRow-1')),
      findsNothing,
    );
  });

  testWidgets('valid link add then save writes full ordered list', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await _pump(tester, overrides: _overrides(port));
    await _openEdit(tester);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('artworkDetailLinkField')),
        matching: find.byType(EditableText),
      ),
      'https://example.org/b',
    );
    await tester.tap(find.byKey(const Key('artworkDetailAddLink')));
    await tester.pump();
    await _confirmSave(tester);

    expect(port.linkWrites.single, <String>[
      'https://example.com/a',
      'https://example.org/b',
    ]);
  });

  testWidgets('link list at 50 blocks further adds', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    final ImageSetArtwork full = ImageSetArtwork(
      artworkId: 'w1',
      title: 'Work One',
      pageImageIds: const <String>['i1'],
      links: List<String>.generate(50, (int i) => 'https://example.com/$i'),
    );
    await _pump(tester, overrides: _overrides(port, artwork: full));
    await _openEdit(tester);

    expect(
      tester
          .widget<M3EButton>(find.byKey(const Key('artworkDetailAddLink')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedTextField>(
            find.byKey(const Key('artworkDetailLinkField')),
          )
          .enabled,
      isFalse,
    );
  });

  testWidgets('readonly facets render and no author entry exists', (
    WidgetTester tester,
  ) async {
    await _pump(tester, overrides: _overrides(_RecordingPort()));

    expect(find.text('tag-a'), findsOneWidget);
    expect(find.text('作者'), findsNothing);
    expect(find.byKey(const Key('artworkDetailTitleField')), findsNothing);
  });

  testWidgets('edit dialog exposes tag parody character without author', (
    WidgetTester tester,
  ) async {
    await _pump(tester, overrides: _overrides(_RecordingPort()));
    await _openEdit(tester);

    expect(
      find.byKey(const ValueKey<String>('artworkFacet-tag')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('artworkFacet-parody')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('artworkFacet-character')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('artworkFacet-author')),
      findsNothing,
    );
  });

  testWidgets('Artwork saves only the changed single-select catalog by ID', (
    tester,
  ) async {
    final catalog = _ArtworkCatalog();
    final port = _RecordingPort();
    await _pump(
      tester,
      overrides: [
        ..._overrides(port),
        chipCatalogRepoProvider.overrideWithValue(catalog),
      ],
    );
    await _openEdit(tester);
    expect(find.text('Hidden'), findsNothing);
    await tester.ensureVisible(find.text('Style').last);
    await tester.tap(find.text('Style').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pastel'));
    await tester.pumpAndSettle();
    await _confirmSave(tester);
    expect(catalog.writes, [
      {
        4: [12],
      },
    ]);
    expect(port.facetWrites, isEmpty);
  });

  testWidgets('image set entry shows parent name', (WidgetTester tester) async {
    await _pump(tester, overrides: _overrides(_RecordingPort()));

    expect(find.byKey(const Key('artworkDetailImageSetEntry')), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
  });

  testWidgets(
    'tag free-text submit then save writes full tag list through Artwork port',
    (WidgetTester tester) async {
      final _RecordingPort port = _RecordingPort();
      await _pump(tester, overrides: _overrides(port));
      await _openEdit(tester);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>('artworkFacet-tag')),
          matching: find.byType(EditableText),
        ),
        'tag-new',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await _confirmSave(tester);

      expect(port.facetWrites.single.tags, <String>['tag-a', 'tag-new']);
      expect(port.facetWrites.single.parodies, isEmpty);
      expect(port.facetWrites.single.characters, isEmpty);
    },
  );

  const ImageSetArtwork otherWork = ImageSetArtwork(
    artworkId: 'w2',
    title: 'Work Two',
    pageImageIds: <String>['i3'],
  );

  Future<void> pumpManage(
    WidgetTester tester,
    _RecordingPort port, {
    List<ImageSetArtwork> others = const <ImageSetArtwork>[],
  }) async {
    await _pump(tester, overrides: _overrides(port, others: others));
    await _openManage(tester);
  }

  bool splitEnabled(WidgetTester tester) =>
      tester
          .widget<M3EButton>(find.byKey(const Key('artworkDetailSplit')))
          .onPressed !=
      null;

  testWidgets('page multi-select enables split only when pages remain', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await pumpManage(tester, port);

    expect(splitEnabled(tester), isFalse);
    await tester.tap(find.byKey(const ValueKey<String>('artworkPageCell-i1')));
    await tester.pump();
    expect(splitEnabled(tester), isTrue);
    expect(find.byKey(const Key('artworkDetailSplitHint')), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('artworkPageCell-i2')));
    await tester.pump();
    expect(splitEnabled(tester), isFalse);
    expect(find.text('至少保留一页在本作品中'), findsOneWidget);
  });

  testWidgets('split shows T/P/C copy hint then writes after confirm', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await pumpManage(tester, port);
    await tester.tap(find.byKey(const ValueKey<String>('artworkPageCell-i1')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('artworkDetailSplit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tag / Parody / Character'), findsOneWidget);
    expect(port.splits, isEmpty);

    await tester.tap(find.text('拆分'));
    await tester.pumpAndSettle();

    expect(port.splits.single, 'w1:i1');
  });

  testWidgets('move picks target artwork then writes after confirm', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await pumpManage(tester, port, others: const <ImageSetArtwork>[otherWork]);
    await tester.tap(find.byKey(const ValueKey<String>('artworkPageCell-i1')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('artworkDetailMove')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('artworkMoveTarget-w2')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('移动'));
    await tester.pumpAndSettle();

    expect(port.moves.single, 'w1->w2:i1');
  });

  testWidgets('move without other artworks explains why and cannot pick', (
    WidgetTester tester,
  ) async {
    final _RecordingPort port = _RecordingPort();
    await pumpManage(tester, port);
    await tester.tap(find.byKey(const ValueKey<String>('artworkPageCell-i1')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('artworkDetailMove')));
    await tester.pumpAndSettle();

    expect(find.text('图集内没有其他作品'), findsOneWidget);
    expect(port.moves, isEmpty);
  });
}
