import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_empty_state.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_page.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/card_letterboxed_cover_image.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

const ImageSet _root = ImageSet(
  imageSetId: 'root',
  libraryId: 'img-1',
  relativePath: '',
  name: 'legacy-root',
  isRoot: true,
);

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

List<ImageSetImage> _alphaImages = <ImageSetImage>[_image1];

final Uint8List _png1x1 = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xDE,
  0x00,
  0x00,
  0x00,
  0x0C,
  0x49,
  0x44,
  0x41,
  0x54,
  0x08,
  0xD7,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0x00,
  0x00,
  0x00,
  0x03,
  0x00,
  0x01,
  0x00,
  0x05,
  0xFE,
  0xD4,
  0xEF,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

class _Probe {
  final List<ImageSetReaderEntry> entries = <ImageSetReaderEntry>[];
  final List<String> editedArtworks = <String>[];
  final List<List<String>> trashed = <List<String>>[];
  final List<({String target, List<String> sources})> merged =
      <({String target, List<String> sources})>[];
  String? lastFacetsImageSetId;
  ImageSetLibraryGates gates = const ImageSetLibraryGates(
    resourceMutation: false,
  );
}

class _RecordingNavigator implements AppNavigator {
  _RecordingNavigator(this._probe);

  final _Probe _probe;

  @override
  void pushImageSetArtworkDetail({
    required String libraryId,
    required String imageSetId,
    required String artworkId,
  }) => _probe.editedArtworks.add('$libraryId/$imageSetId/$artworkId');

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<Override> _overrides(
  _Probe probe, {
  ImageSetFacets facets = ImageSetFacets.empty,
  ImageSet imageSet = _alpha,
  List<ImageSetImage>? browseImages,
  ImageSetLibraryGates? gates,
  List<ImageSetArtwork> artworks = const <ImageSetArtwork>[],
  int hiddenArtworks = 0,
}) {
  final List<ImageSetImage> browse =
      browseImages ??
      (imageSet.imageSetId == _alpha.imageSetId
          ? _alphaImages
          : const <ImageSetImage>[]);
  return <Override>[
    libraryRevisionStateProvider.overrideWithValue(
      const LibraryRevisionState(),
    ),
    imageSetImagesQueryProvider.overrideWithValue(
      (String libraryId, String imageSetId) async =>
          imageSetId == _alpha.imageSetId ? browse : const <ImageSetImage>[],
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
    imageSetReaderEntryCommandProvider.overrideWithValue(probe.entries.add),
    appNavigatorProvider.overrideWithValue(_RecordingNavigator(probe)),
    imageSetTrashArtworksCommandProvider.overrideWithValue(({
      required String libraryId,
      required List<String> artworkIds,
    }) async {
      probe.trashed.add(artworkIds);
    }),
    imageSetMergeArtworksCommandProvider.overrideWithValue(({
      required String libraryId,
      required String targetArtworkId,
      required List<String> sourceArtworkIds,
    }) async {
      probe.merged.add((target: targetArtworkId, sources: sourceArtworkIds));
    }),
    imageSetFacetsQueryProvider.overrideWithValue((String imageSetId) async {
      probe.lastFacetsImageSetId = imageSetId;
      return facets;
    }),
    imageSetArtworksProvider.overrideWith(
      (Ref ref, ImageSetArtworkScope scope) async => artworks,
    ),
    imageSetHiddenArtworkCountProvider.overrideWith(
      (Ref ref, ImageSetArtworkScope scope) async => hiddenArtworks,
    ),
    imageSetLibraryGatesQueryProvider.overrideWithValue(
      (_) async => gates ?? probe.gates,
    ),
    imageSetCopyImagesInCommandProvider.overrideWithValue(
      (_, _, _) async => const <ImageSetImage>[],
    ),
  ];
}

Future<void> _pumpDetail(
  WidgetTester tester, {
  required List<Override> overrides,
  ImageSet imageSet = _alpha,
}) => pumpLocalizedApp(
  tester,
  overrides: overrides,
  home: ImageSetDetailPage(libraryId: imageSet.libraryId, imageSet: imageSet),
);

void main() {
  setUp(() {
    _alphaImages = <ImageSetImage>[_image1];
  });

  testWidgets('renders bound facet names from injected query', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        facets: const ImageSetFacets(
          authors: <String>['Alice'],
          tags: <String>['tag-a'],
          parodies: <String>['Series X'],
          characters: <String>['Char'],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(probe.lastFacetsImageSetId, 'a');
    expect(find.text('作者'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
    expect(find.text('tag-a'), findsOneWidget);
    expect(find.text('原作'), findsOneWidget);
    expect(find.text('Series X'), findsOneWidget);
    expect(find.text('角色'), findsOneWidget);
    expect(find.text('Char'), findsOneWidget);
    expect(find.text('暂无'), findsNothing);
  });

  testWidgets('omits unbound facet rows without empty placeholders', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(tester, overrides: _overrides(probe));
    await tester.pumpAndSettle();

    expect(find.text('作者'), findsNothing);
    expect(find.text('标签'), findsNothing);
    expect(find.text('原作'), findsNothing);
    expect(find.text('角色'), findsNothing);
    expect(find.text('暂无'), findsNothing);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('1 张'), findsOneWidget);
  });

  testWidgets('title uses name only even when isRoot', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      imageSet: _root,
      overrides: _overrides(probe, imageSet: _root),
    );
    await tester.pumpAndSettle();

    expect(find.text('legacy-root'), findsOneWidget);
    expect(find.text('未分类'), findsNothing);
  });

  testWidgets('no manage workspace entry on detail', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(tester, overrides: _overrides(probe));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('管理工作区'), findsNothing);
    expect(find.text('管理工作区'), findsNothing);
  });

  testWidgets('detail browse has no bottom submissions section', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(tester, overrides: _overrides(probe));
    await tester.pumpAndSettle();

    expect(find.text('投稿'), findsNothing);
    expect(find.textContaining('尚无投稿'), findsNothing);
    expect(find.text('新建'), findsNothing);
  });

  testWidgets('detail cover is enlarged and tonal add shows when mutation on', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe()
      ..gates = const ImageSetLibraryGates(resourceMutation: true);
    await _pumpDetail(tester, overrides: _overrides(probe));
    await tester.pumpAndSettle();

    final Size coverSize = tester.getSize(
      find.byKey(const Key('imageSetDetailCover')),
    );
    expect(coverSize.width, greaterThanOrEqualTo(160));
    expect(find.byKey(const Key('imageSetDetailAdd')), findsOneWidget);
    expect(find.text('复制图片入库'), findsOneWidget);
  });

  testWidgets('tonal add hidden when resource mutation off', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(tester, overrides: _overrides(probe));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('imageSetDetailAdd')), findsNothing);
  });

  testWidgets(
    'grid renders comic-style cards with title and page-count subtitle',
    (WidgetTester tester) async {
      final _Probe probe = _Probe();
      await _pumpDetail(
        tester,
        overrides: _overrides(
          probe,
          browseImages: <ImageSetImage>[_image1, _image2],
          artworks: const <ImageSetArtwork>[
            ImageSetArtwork(
              artworkId: 'w1',
              title: 'Work One',
              pageImageIds: <String>['i1'],
            ),
            ImageSetArtwork(
              artworkId: 'w2',
              title: 'Work Two',
              pageImageIds: <String>['i2', 'i1'],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Work One'), findsOneWidget);
      expect(find.text('Work Two'), findsOneWidget);
      expect(find.text('1 页'), findsOneWidget);
      expect(find.text('2 页'), findsOneWidget);
      expect(find.byType(ComicCatalogCardShell), findsNWidgets(2));
      // Artwork covers must paint letterboxed thumbs, not stuck gray placeholders.
      expect(find.byType(CardLetterboxedCoverImage), findsNWidgets(2));
      expect(find.byType(ComicCoverPlaceholder), findsNothing);
    },
  );

  testWidgets('all-trashed artworks show trashed empty state', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1],
        hiddenArtworks: 2,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('此图集的作品都在回收站中'), findsOneWidget);
    expect(find.text('请在图集的回收站区域恢复'), findsOneWidget);
  });

  testWidgets('images without artworks show the unorganized empty state', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1],
        artworks: const <ImageSetArtwork>[],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('图片尚未整理为作品'), findsOneWidget);
    expect(find.text('运行库同步以整理作品'), findsOneWidget);
  });

  testWidgets(
    'no images shows empty state with copy-in next step when mutation on',
    (WidgetTester tester) async {
      final _Probe probe = _Probe()
        ..gates = const ImageSetLibraryGates(resourceMutation: true);
      await _pumpDetail(
        tester,
        overrides: _overrides(probe, browseImages: const <ImageSetImage>[]),
      );
      await tester.pumpAndSettle();

      expect(find.text('该图集没有图片'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ImageSetArtworkEmptyState),
          matching: find.text('复制图片入库'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('facet groups truncate to preview count and 更多 expands', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        facets: ImageSetFacets(
          tags: List<String>.generate(10, (int i) => 't$i'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('t7'), findsOneWidget);
    expect(find.text('t8'), findsNothing);
    expect(find.text('更多（2）'), findsOneWidget);

    await tester.tap(find.byKey(const Key('imageSetFacetMoreToggle')));
    await tester.pumpAndSettle();

    expect(find.text('t8'), findsOneWidget);
    expect(find.text('收起'), findsOneWidget);
  });

  const ImageSetArtwork work = ImageSetArtwork(
    artworkId: 'w1',
    title: 'Work One',
    pageImageIds: <String>['i1'],
  );

  testWidgets('阅读全部 opens whole set from first image, no artwork scope', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1, _image2],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('imageSetDetailReadAll')));
    await tester.pump();

    expect(probe.entries.single.imageSetId, 'a');
    expect(probe.entries.single.imageSetImageId, 'i1');
    expect(probe.entries.single.index, 0);
    expect(probe.entries.single.artworkId, isNull);
  });

  testWidgets(
    'tapping an artwork opens artwork detail for that artwork',
    (WidgetTester tester) async {
      final _Probe probe = _Probe();
      await _pumpDetail(
        tester,
        overrides: _overrides(
          probe,
          browseImages: <ImageSetImage>[_image1],
          artworks: const <ImageSetArtwork>[work],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('w1')));
      await tester.pump();

      expect(probe.entries, isEmpty);
      expect(probe.editedArtworks.single, 'img-1/a/w1');
    },
  );

  testWidgets(
    'desktop secondary tap shows artwork pointer menu with same action',
    (WidgetTester tester) async {
      final _Probe probe = _Probe();
      await _pumpDetail(
        tester,
        overrides: _overrides(
          probe,
          browseImages: <ImageSetImage>[_image1],
          artworks: const <ImageSetArtwork>[work],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('w1')),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('阅读此作品'));
      await tester.pumpAndSettle();

      expect(probe.entries.single.artworkId, 'w1');
    },
  );

  testWidgets('mobile long press shows artwork bottom sheet with same action', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1],
        artworks: const <ImageSetArtwork>[work],
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const ValueKey<String>('w1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('imageSetArtworkAction-阅读此作品')),
    );
    await tester.pumpAndSettle();

    expect(probe.entries.single.artworkId, 'w1');
  });

  testWidgets('desktop artwork menu trashes only after confirm', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1],
        artworks: const <ImageSetArtwork>[work],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('w1')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('移入回收站'));
    await tester.pumpAndSettle();
    expect(probe.trashed, isEmpty);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(probe.trashed.single, <String>['w1']);
  });

  testWidgets('mobile trash action cancelled keeps artwork', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1],
        artworks: const <ImageSetArtwork>[work],
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const ValueKey<String>('w1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('imageSetArtworkAction-移入回收站')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(probe.trashed, isEmpty);
  });

  testWidgets('edit action opens artwork detail for that artwork', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1],
        artworks: const <ImageSetArtwork>[work],
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const ValueKey<String>('w1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('imageSetArtworkAction-编辑作品')),
    );
    await tester.pumpAndSettle();

    expect(probe.editedArtworks.single, 'img-1/a/w1');
  });

  const ImageSetArtwork work2 = ImageSetArtwork(
    artworkId: 'w2',
    title: 'Work Two',
    pageImageIds: <String>['i2'],
  );

  Future<void> pumpTwoWorks(WidgetTester tester, _Probe probe) async {
    await _pumpDetail(
      tester,
      overrides: _overrides(
        probe,
        browseImages: <ImageSetImage>[_image1, _image2],
        artworks: const <ImageSetArtwork>[work, work2],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('imageSetDetailMore')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('多选'));
    await tester.pumpAndSettle();
  }

  bool buttonEnabled(WidgetTester tester, Key key) =>
      tester.widget<M3EButton>(find.byKey(key)).onPressed != null;

  testWidgets('multi-select: tap toggles selection, merge needs two', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await pumpTwoWorks(tester, probe);

    expect(find.text('已选 0 个'), findsOneWidget);
    expect(buttonEnabled(tester, const Key('imageSetSelectionMerge')), isFalse);
    expect(buttonEnabled(tester, const Key('imageSetSelectionTrash')), isFalse);
    expect(find.text('至少选择 2 个作品才能合并'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('w1')));
    await tester.pump();
    expect(find.text('已选 1 个'), findsOneWidget);
    expect(buttonEnabled(tester, const Key('imageSetSelectionMerge')), isFalse);
    expect(buttonEnabled(tester, const Key('imageSetSelectionTrash')), isTrue);
    expect(find.text('至少选择 2 个作品才能合并'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('w2')));
    await tester.pump();
    expect(find.text('已选 2 个'), findsOneWidget);
    expect(buttonEnabled(tester, const Key('imageSetSelectionMerge')), isTrue);
    expect(find.text('至少选择 2 个作品才能合并'), findsNothing);
    expect(find.byType(M3ECheckbox), findsNWidgets(2));
  });

  testWidgets('multi-select: tapping artwork does not read while selecting', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await pumpTwoWorks(tester, probe);

    await tester.tap(find.byKey(const ValueKey<String>('w1')));
    await tester.pump();

    expect(probe.entries, isEmpty);
  });

  testWidgets(
    'multi-select: exit clears selection and restores open-detail tap',
    (WidgetTester tester) async {
      final _Probe probe = _Probe();
      await pumpTwoWorks(tester, probe);
      await tester.tap(find.byKey(const ValueKey<String>('w1')));
      await tester.pump();

      await tester.tap(find.byIcon(Symbols.close));
      await tester.pumpAndSettle();
      expect(find.byType(M3ECheckbox), findsNothing);

      await tester.tap(find.byKey(const ValueKey<String>('w1')));
      await tester.pump();
      expect(probe.entries, isEmpty);
      expect(probe.editedArtworks.single, 'img-1/a/w1');
    },
  );

  testWidgets('batch trash moves all selected after confirm', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await pumpTwoWorks(tester, probe);
    await tester.tap(find.byKey(const ValueKey<String>('w1')));
    await tester.tap(find.byKey(const ValueKey<String>('w2')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('imageSetSelectionTrash')));
    await tester.pumpAndSettle();
    expect(probe.trashed, isEmpty);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(probe.trashed.single, <String>['w1', 'w2']);
    expect(find.text('多选'), findsNothing);
  });

  testWidgets('merge keeps first selected as target and removes the rest', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await pumpTwoWorks(tester, probe);
    await tester.tap(find.byKey(const ValueKey<String>('w2')));
    await tester.tap(find.byKey(const ValueKey<String>('w1')));
    await tester.pump();

    await tester.tap(find.byKey(const Key('imageSetSelectionMerge')));
    await tester.pumpAndSettle();
    expect(probe.merged, isEmpty);

    await tester.tap(find.text('合并').last);
    await tester.pumpAndSettle();

    expect(probe.merged.single.target, 'w1');
    expect(probe.merged.single.sources, <String>['w2']);
  });

}
