import 'dart:typed_data';

import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_body.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_layout.dart';
import 'package:hentai_library/features/library_browse/presentation/author/widgets/fanbox_brand_icon.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simple_icons/simple_icons.dart';

import '../../../../../../../widgetbook/lab/theme/md3e_theme.dart';
import '../../../../../../support/fakes/author_repository_test_fakes.dart';
import '../../../../../../support/pump_localized_app.dart';

class _StubAuthorRepository extends EmptyAuthorRepository {
  final List<(int, String)> renames = <(int, String)>[];
  final List<(AuthorLinkPlatform, String)> addedLinks =
      <(AuthorLinkPlatform, String)>[];
  final List<(int, int)> deletedLinks = <(int, int)>[];
  List<AuthorLink> links = const <AuthorLink>[];

  @override
  Future<void> rename(String oldName, String newName) async {
    throw StateError('Author details must rename by stable identity');
  }

  @override
  Future<void> renameById(int authorId, String newName) async {
    renames.add((authorId, newName));
  }

  @override
  Future<AuthorDetail?> getDetail({
    required int authorId,
    required bool showR18,
  }) async {
    return AuthorDetail(
      id: authorId,
      name: 'Alice',
      verified: true,
      links: links,
      tags: const <AuthorFacetCount>[],
      parodies: const <AuthorFacetCount>[],
      characters: const <AuthorFacetCount>[],
      topComics: const <AuthorTopComic>[],
      comicCount: 0,
      image: (
        avatarSource: AuthorImageSource.none,
        backgroundSource: AuthorImageSource.none,
      ),
    );
  }

  @override
  Future<Uint8List?> loadImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async => null;

  @override
  Future<AuthorLink> addLink({
    required int authorId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {
    addedLinks.add((platform, url));
    return (id: 1, platform: platform, url: url, sortKey: 0);
  }

  @override
  Future<void> deleteLink({required int authorId, required int linkId}) async {
    deletedLinks.add((authorId, linkId));
  }
}

Future<void> _pumpBody(WidgetTester tester, _StubAuthorRepository repo) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(800, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);

  final List<Override> overrides = <Override>[
    ...libraryBrowsePreferencesOverrides(),
    authorRepoProvider.overrideWithValue(repo),
  ];
  final M3EThemeData m3e = buildThemeData(brightness: Brightness.light);
  await pumpLocalizedApp(
    tester,
    overrides: overrides,
    theme: buildAppTheme(Brightness.light),
    home: ThemeScope(
      m3e: m3e,
      child: const Scaffold(
        body: SingleChildScrollView(child: AuthorDetailBody(authorId: 1)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows author name and hides empty comics section', (
    WidgetTester tester,
  ) async {
    await _pumpBody(tester, _StubAuthorRepository());

    expect(find.text('Alice'), findsWidgets);
    expect(find.text('漫画 · 0'), findsNothing);
  });

  testWidgets('page header edit button opens adaptive edit author dialog', (
    WidgetTester tester,
  ) async {
    final _StubAuthorRepository repo = _StubAuthorRepository();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final AuthorDetail detail = (await repo.getDetail(
      authorId: 1,
      showR18: true,
    ))!;
    final List<Override> overrides = <Override>[
      ...libraryBrowsePreferencesOverrides(),
      authorRepoProvider.overrideWithValue(repo),
    ];
    final M3EThemeData m3e = buildThemeData(brightness: Brightness.light);
    await pumpLocalizedApp(
      tester,
      overrides: overrides,
      theme: buildAppTheme(Brightness.light),
      home: ThemeScope(
        m3e: m3e,
        child: Scaffold(
          body: AuthorDetailLayout(detail: detail),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Symbols.edit));
    await tester.pumpAndSettle();

    expect(find.text('编辑作者'), findsOneWidget);
    expect(find.text('名称'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (Widget w) => w is OutlinedTextField && w.label == '链接',
      ),
      findsOneWidget,
    );
    expect(repo.renames, isEmpty);
  });

  testWidgets('link chips have no delete affordance on detail surface', (
    WidgetTester tester,
  ) async {
    final _StubAuthorRepository repo = _StubAuthorRepository()
      ..links = <AuthorLink>[
        (
          id: 7,
          platform: AuthorLinkPlatform.pixiv,
          url: 'https://www.pixiv.net/users/42',
          sortKey: 0,
        ),
      ];
    await _pumpBody(tester, repo);

    expect(find.byIcon(M3EIcons.close), findsNothing);
    expect(repo.deletedLinks, isEmpty);
  });

  testWidgets('verified badge uses primary color without alias rows', (
    WidgetTester tester,
  ) async {
    await _pumpBody(tester, _StubAuthorRepository());

    final Icon badge = tester.widget<Icon>(find.byIcon(Symbols.verified));
    final M3EThemeData theme = M3ETheme.of(tester.element(find.text('Alice')));
    expect(badge.color, theme.colorScheme.primary);
    expect(find.textContaining('alias'), findsNothing);
    expect(find.textContaining('别名'), findsNothing);
  });

  testWidgets('brand chips render for creative platforms', (
    WidgetTester tester,
  ) async {
    final _StubAuthorRepository repo = _StubAuthorRepository()
      ..links = <AuthorLink>[
        (
          id: 1,
          platform: AuthorLinkPlatform.pixiv,
          url: 'https://www.pixiv.net/users/42',
          sortKey: 0,
        ),
        (
          id: 2,
          platform: AuthorLinkPlatform.fanbox,
          url: 'https://alice.fanbox.cc/',
          sortKey: 1,
        ),
        (
          id: 3,
          platform: AuthorLinkPlatform.other,
          url: 'https://example.com/me',
          sortKey: 2,
        ),
      ];
    await _pumpBody(tester, repo);

    expect(find.byIcon(SimpleIcons.pixiv), findsOneWidget);
    expect(find.byType(FanboxBrandIcon), findsOneWidget);
    expect(find.byIcon(LucideIcons.globe), findsOneWidget);
    expect(find.byIcon(Symbols.verified), findsOneWidget);
  });

  testWidgets('link icons stay without remove control on desktop', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;

    final _StubAuthorRepository repo = _StubAuthorRepository()
      ..links = <AuthorLink>[
        (
          id: 7,
          platform: AuthorLinkPlatform.pixiv,
          url: 'https://www.pixiv.net/users/42',
          sortKey: 0,
        ),
      ];
    await _pumpBody(tester, repo);

    expect(find.byIcon(SimpleIcons.pixiv), findsOneWidget);
    expect(find.byIcon(M3EIcons.close), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });
}
