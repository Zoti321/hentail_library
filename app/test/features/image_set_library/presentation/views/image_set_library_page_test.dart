import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_browse_preferences_repository.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_reader_entry.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_cover_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_card.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_cover.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_detail_page.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_library_page.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/application/contracts/app_navigator.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/presentation/providers/app_navigator_provider.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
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

const List<ImageSetImage> _alphaImages = <ImageSetImage>[
  ImageSetImage(
    imageSetImageId: 'i1',
    imageSetId: 'a',
    libraryId: 'img-1',
    carrierRelativePath: 'alpha/1.jpg',
    memberPath: '',
    carrierKind: 'loose',
    name: '1.jpg',
  ),
  ImageSetImage(
    imageSetImageId: 'i2',
    imageSetId: 'a',
    libraryId: 'img-1',
    carrierRelativePath: 'alpha/pack.zip',
    memberPath: '2.png',
    carrierKind: 'zip',
    name: '2.png',
  ),
];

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

const LibrarySyncState _idle = (
  running: false,
  cancelled: false,
  targetLibraryId: null,
  error: null,
  progress: null,
);

class _Probe {
  final List<ImageSetReaderEntry> entries = <ImageSetReaderEntry>[];
  ImageSetBrowsePreferences? lastPreferences;
  PageRequest? lastRequest;
}

final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

class _TestAppNavigator implements AppNavigator {
  _TestAppNavigator(this._key);

  final GlobalKey<NavigatorState> _key;

  @override
  void pushImageSetDetail(String libraryId, String imageSetId) {
    final ImageSet imageSet = switch (imageSetId) {
      'a' => _alpha,
      'root' => _root,
      _ => throw StateError('unknown image set: $imageSetId'),
    };
    _key.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ImageSetDetailPage(libraryId: libraryId, imageSet: imageSet),
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MemoryPrefs implements ImageSetBrowsePreferencesRepository {
  final _values = <String, ImageSetBrowsePreferences>{};

  @override
  Future<void> migrateLegacy(Iterable<String> libraryIds) async {}

  @override
  Future<ImageSetBrowsePreferences> load(String libraryId) async =>
      _values[libraryId] ?? ImageSetBrowsePreferences.defaults;

  @override
  Future<void> save(
    String libraryId,
    ImageSetBrowsePreferences preferences,
  ) async {
    _values[libraryId] = preferences;
  }

  @override
  Future<void> reset(String libraryId) async {
    _values.remove(libraryId);
  }
}

List<Override> _overrides(_Probe probe, {LibrarySyncState sync = _idle}) {
  final _MemoryPrefs prefs = _MemoryPrefs();
  return <Override>[
    libraryRevisionStateProvider.overrideWithValue(
      const LibraryRevisionState(),
    ),
    librarySyncStateProvider.overrideWithValue(sync),
    imageSetBrowsePreferencesRepositoryProvider.overrideWithValue(prefs),
    imageSetCatalogPageQueryProvider.overrideWithValue(({
      required String libraryId,
      required PageRequest request,
      required ImageSetBrowsePreferences preferences,
    }) async {
      probe.lastPreferences = preferences;
      probe.lastRequest = request;
      final List<ImageSet> source =
          preferences.authors.any.contains('only-alpha')
          ? <ImageSet>[_alpha]
          : <ImageSet>[_root, _alpha];
      return PagedImageSetCatalog(
        items: source
            .map(
              (ImageSet set) => ImageSetCatalogItem(
                imageSet: set,
                imageCount: set.imageSetId == 'a' ? 2 : 0,
                createdAt: 0,
              ),
            )
            .toList(),
        totalCount: source.length,
        page: request.page,
        pageSize: request.pageSize,
      );
    }),
    imageSetListQueryProvider.overrideWithValue(
      (String libraryId) async => <ImageSet>[_root, _alpha],
    ),
    imageSetArtworksProvider.overrideWith(
      (Ref ref, ImageSetArtworkScope scope) async => const <ImageSetArtwork>[
        ImageSetArtwork(
          artworkId: 'w1',
          title: '作品一',
          pageImageIds: <String>['i1'],
        ),
      ],
    ),
    imageSetHiddenArtworkCountProvider.overrideWith(
      (Ref ref, ImageSetArtworkScope scope) async => 0,
    ),
    imageSetImagesQueryProvider.overrideWithValue(
      (String libraryId, String imageSetId) async =>
          imageSetId == _alpha.imageSetId
          ? _alphaImages
          : const <ImageSetImage>[],
    ),
    imageSetLibraryGatesQueryProvider.overrideWithValue(
      (_) async => const ImageSetLibraryGates(resourceMutation: false),
    ),
    imageSetFacetsQueryProvider.overrideWithValue(
      (String imageSetId) async => ImageSetFacets.empty,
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
    appNavigatorProvider.overrideWithValue(_TestAppNavigator(_navigatorKey)),
  ];
}

Future<void> _pumpPage(WidgetTester tester, List<Override> overrides) =>
    pumpLocalizedApp(
      tester,
      overrides: overrides,
      home: Navigator(
        key: _navigatorKey,
        onGenerateRoute: (RouteSettings settings) => MaterialPageRoute<void>(
          builder: (_) => const ImageSetLibraryPage(
            libraryId: 'img-1',
            displayName: 'Gallery',
          ),
        ),
      ),
    );

void main() {
  test('each gallery query reads its own filters and page size', () async {
    final probe = _Probe();
    final container = ProviderContainer.test(overrides: _overrides(probe));
    final repository = container.read(
      imageSetBrowsePreferencesRepositoryProvider,
    );
    const first = ImageSetBrowsePreferences(
      authors: ImageSetFacetFilter(any: {'only-alpha'}),
      pageSize: 100,
    );
    await repository.save('img-1', first);
    final firstPage = await container.read(
      imageSetCatalogPageProvider('img-1').future,
    );
    expect(firstPage.totalCount, 1);
    expect(firstPage.pageSize, 100);
    final secondPage = await container.read(
      imageSetCatalogPageProvider('img-2').future,
    );
    expect(secondPage.totalCount, 2);
    expect(secondPage.pageSize, 50);
  });

  testWidgets('defaults to card grid with stored names and covers', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpPage(tester, _overrides(probe));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('打开筛选、分组与排序'), findsOneWidget);
    expect(find.byType(CatalogViewModeButtonGroup), findsOneWidget);
    expect(find.byType(ImageSetCard), findsNWidgets(2));
    expect(find.byType(ImageSetCover), findsWidgets);
    expect(find.text('legacy-root'), findsOneWidget);
    expect(find.text('未分类'), findsNothing);
    expect(find.text('alpha'), findsOneWidget);
    expect(find.text('2 张'), findsOneWidget);
    expect(find.text('0 张'), findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('filter sheet applies preferences and narrows catalog', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpPage(tester, _overrides(probe));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('打开筛选、分组与排序'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('imageSetFilterSortBody')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('imageSetFilterReset')),
      findsOneWidget,
    );
    expect(find.text('筛选、分组与排序'), findsOneWidget);
    expect(find.text('仅显示有图片的图集'), findsNothing);
    expect(find.text('作者'), findsOneWidget);
    expect(find.text('原作'), findsOneWidget);
    expect(find.text('角色'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
    await tester.tap(find.text('原作'));
    await tester.pumpAndSettle();
    expect(find.byType(M3ESearchBar), findsOneWidget);
    expect(find.text('未绑定原作'), findsNothing);
    await tester.tap(find.text('作者'));
    await tester.pumpAndSettle();
    expect(find.text('未绑定作者'), findsNothing);
    expect(find.text('未绑定标签'), findsNothing);
    expect(find.text('未绑定角色'), findsNothing);
    final Finder authorSearch = find.byType(M3ESearchBar).first;
    await tester.tap(authorSearch);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: authorSearch, matching: find.byType(EditableText)),
      'only-alpha',
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.byType(ImageSetCard), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    expect(probe.lastPreferences?.authors.any, <String>{'only-alpha'});
  });

  testWidgets('toggles to list with leading cover thumbs', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpPage(tester, _overrides(probe));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('列表视图'));
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsNWidgets(2));
    expect(find.byType(ImageSetCard), findsNothing);
    expect(find.byType(ImageSetCover), findsNWidgets(2));
    expect(find.text('legacy-root'), findsOneWidget);
  });

  testWidgets(
    'list Scrollbar shares an explicit controller on desktop surface',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final _Probe probe = _Probe();
      await _pumpPage(tester, _overrides(probe));
      await tester.pumpAndSettle();

      expect(find.byType(Scrollbar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'card tap opens detail without empty meta and with artwork tiles',
    (WidgetTester tester) async {
      final _Probe probe = _Probe();
      await _pumpPage(tester, _overrides(probe));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('imageSet-a')));
      await tester.pumpAndSettle();

      expect(find.text('alpha'), findsWidgets);
      expect(find.text('2 张'), findsOneWidget);
      expect(find.text('作者'), findsNothing);
      expect(find.text('标签'), findsNothing);
      expect(find.text('原作'), findsNothing);
      expect(find.text('角色'), findsNothing);
      expect(find.text('暂无'), findsNothing);
      expect(find.byKey(const ValueKey<String>('w1')), findsOneWidget);
      expect(find.text('作品一'), findsOneWidget);
      expect(find.text('1.jpg'), findsNothing);
      expect(find.text('2.png'), findsNothing);
    },
  );

  testWidgets(
    'a run with no known active target never paints this gallery busy',
    (tester) async {
      await _pumpPage(
        tester,
        _overrides(
          _Probe(),
          sync: (
            running: true,
            cancelled: false,
            targetLibraryId: null,
            error: null,
            progress: null,
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('imageSetSyncProgress')),
        findsNothing,
      );
    },
  );

  testWidgets('shows sync progress when library sync is running', (
    WidgetTester tester,
  ) async {
    final _Probe probe = _Probe();
    await _pumpPage(
      tester,
      _overrides(
        probe,
        sync: (
          running: true,
          cancelled: false,
          targetLibraryId: 'img-1',
          error: null,
          progress: null,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey<String>('imageSetSyncProgress')),
      findsOneWidget,
    );
    expect(find.textContaining('正在同步图集'), findsOneWidget);
  });
}
