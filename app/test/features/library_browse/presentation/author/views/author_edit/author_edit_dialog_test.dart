import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_metadata/domain/author.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/author/actions/author_edit_presenters.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../../../support/fakes/author_repository_test_fakes.dart';
import '../../../../../../support/pump_localized_app.dart';
import '../../../../../../../widgetbook/lab/theme/md3e_theme.dart';

class _RecordingAuthorRepository extends EmptyAuthorRepository {
  final List<(int, String)> renames = <(int, String)>[];
  final List<(AuthorLinkPlatform, String)> addedLinks =
      <(AuthorLinkPlatform, String)>[];
  final List<(int, int)> deletedLinks = <(int, int)>[];
  List<Author> authors = <Author>[
    Author(id: 1, name: 'Alice'),
    Author(id: 2, name: 'Bob'),
  ];

  @override
  Future<List<Author>> listAll() async => authors;

  @override
  Future<void> renameById(int authorId, String newName) async {
    renames.add((authorId, newName));
  }

  @override
  Future<AuthorLink> addLink({
    required int authorId,
    required AuthorLinkPlatform platform,
    required String url,
  }) async {
    addedLinks.add((platform, url));
    return (id: 99, platform: platform, url: url, sortKey: 0);
  }

  @override
  Future<void> deleteLink({required int authorId, required int linkId}) async {
    deletedLinks.add((authorId, linkId));
  }

  @override
  Future<Uint8List?> loadImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async => null;
}

const AuthorDetail _detail = AuthorDetail(
  id: 1,
  name: 'Alice',
  verified: true,
  links: <AuthorLink>[
    (
      id: 7,
      platform: AuthorLinkPlatform.pixiv,
      url: 'https://www.pixiv.net/users/42',
      sortKey: 0,
    ),
  ],
  tags: <AuthorFacetCount>[],
  parodies: <AuthorFacetCount>[],
  characters: <AuthorFacetCount>[],
  topComics: <AuthorTopComic>[],
  comicCount: 0,
  image: (
    avatarSource: AuthorImageSource.none,
    backgroundSource: AuthorImageSource.none,
  ),
);

Future<AppLocalizations> _openDialog(
  WidgetTester tester,
  _RecordingAuthorRepository repo,
) async {
  configureTestView(tester, const Size(1200, 900));
  final M3EThemeData m3e = buildThemeData(brightness: Brightness.light);
  final List<Override> overrides = <Override>[
    authorRepoProvider.overrideWithValue(repo),
  ];
  await pumpLocalizedApp(
    tester,
    overrides: overrides,
    theme: buildAppTheme(Brightness.light),
    home: ThemeScope(
      m3e: m3e,
      child: Builder(
        builder: (BuildContext context) {
          return Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    showAuthorEditDialog(context: context, detail: _detail),
                child: const Text('open-edit'),
              ),
            ),
          );
        },
      ),
    ),
  );
  await tester.tap(find.text('open-edit'));
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byType(Scaffold)));
}

Finder _nameField() => find.byWidgetPredicate(
  (Widget w) =>
      w is OutlinedTextField && w.label == '显示名',
);

Finder _urlField() => find.byWidgetPredicate(
  (Widget w) =>
      w is OutlinedTextField && w.label == '粘贴主页链接',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('save renames, adds, and deletes links through repository', (
    WidgetTester tester,
  ) async {
    final _RecordingAuthorRepository repo = _RecordingAuthorRepository();
    final AppLocalizations l10n = await _openDialog(tester, repo);

    expect(find.text(l10n.authorDetailEditTitle), findsOneWidget);
    expect(find.text('https://www.pixiv.net/users/42'), findsOneWidget);

    await tester.enterText(_nameField(), 'Carol');
    await tester.tap(find.byIcon(Symbols.close));
    await tester.pump();
    expect(find.text('https://www.pixiv.net/users/42'), findsNothing);
    await tester.enterText(
      _urlField(),
      'https://x.com/carol',
    );
    await tester.tap(find.text(l10n.authorDetailAddLink));
    await tester.pump();
    expect(find.text('https://x.com/carol'), findsOneWidget);

    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(repo.renames, <(int, String)>[(1, 'Carol')]);
    expect(repo.deletedLinks, <(int, int)>[(1, 7)]);
    expect(repo.addedLinks, <(AuthorLinkPlatform, String)>[
      (AuthorLinkPlatform.x, 'https://x.com/carol'),
    ]);
    expect(find.text(l10n.authorDetailEditTitle), findsNothing);
  });

  testWidgets('empty name and invalid creative url block save with inline errors', (
    WidgetTester tester,
  ) async {
    final _RecordingAuthorRepository repo = _RecordingAuthorRepository();
    final AppLocalizations l10n = await _openDialog(tester, repo);

    await tester.enterText(_nameField(), '   ');
    await tester.enterText(
      _urlField(),
      'https://www.pixiv.net/artworks/42',
    );
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(l10n.authorDetailNameEmpty), findsOneWidget);
    expect(repo.renames, isEmpty);
    expect(repo.addedLinks, isEmpty);

    await tester.enterText(_nameField(), 'Alice');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(l10n.authorDetailInvalidProfileUrl), findsOneWidget);
    expect(repo.renames, isEmpty);
    expect(repo.addedLinks, isEmpty);
  });

  testWidgets('duplicate display name is rejected before repository write', (
    WidgetTester tester,
  ) async {
    final _RecordingAuthorRepository repo = _RecordingAuthorRepository();
    final AppLocalizations l10n = await _openDialog(tester, repo);

    await tester.enterText(_nameField(), 'Bob');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(l10n.authorDetailNameDuplicate), findsOneWidget);
    expect(repo.renames, isEmpty);
  });
}
