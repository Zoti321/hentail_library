import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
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
  final List<
    (int, String?, List<int>, List<({AuthorLinkPlatform platform, String url})>)
  >
  applyEdits =
      <
        (
          int,
          String?,
          List<int>,
          List<({AuthorLinkPlatform platform, String url})>,
        )
      >[];
  List<Author> authors = <Author>[
    Author(id: 1, name: 'Alice'),
    Author(id: 2, name: 'Bob'),
  ];
  Future<List<Author>>? pendingAuthors;
  Object? lookupError;
  Object? writeError;
  int lookupCalls = 0;

  @override
  Future<List<Author>> listAll() async {
    lookupCalls++;
    if (lookupError case final Object error) throw error;
    return pendingAuthors ?? authors;
  }

  @override
  Future<void> applyDetailEdit({
    required int authorId,
    String? newName,
    required List<int> deleteLinkIds,
    required List<({AuthorLinkPlatform platform, String url})> newLinks,
  }) async {
    applyEdits.add((authorId, newName, deleteLinkIds, newLinks));
    if (writeError case final Object error) throw error;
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
  (Widget w) => w is OutlinedTextField && w.label == '名称',
);

Finder _urlField() => find.byWidgetPredicate(
  (Widget w) => w is OutlinedTextField && w.label == '链接',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('repeated save taps during name lookup submit one transaction', (
    tester,
  ) async {
    final repo = _RecordingAuthorRepository();
    final lookup = Completer<List<Author>>();
    repo.pendingAuthors = lookup.future;
    final l10n = await _openDialog(tester, repo);
    await tester.enterText(_nameField(), 'Carol');

    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();
    expect(repo.lookupCalls, 1);
    expect(repo.applyEdits, isEmpty);
    expect(tester.widget<OutlinedTextField>(_nameField()).enabled, isFalse);

    lookup.complete(repo.authors);
    await tester.pumpAndSettle();

    expect(repo.applyEdits, hasLength(1));
    expect(find.text(l10n.authorDetailEditTitle), findsNothing);
  });

  testWidgets(
    'lookup failure shows feedback and permits retry without losing pending URL',
    (tester) async {
      final repo = _RecordingAuthorRepository()
        ..lookupError = StateError('lookup unavailable');
      final l10n = await _openDialog(tester, repo);
      await tester.enterText(_nameField(), 'Carol');
      await tester.enterText(_urlField(), 'https://x.com/carol');
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Bad state: lookup unavailable'), findsOneWidget);
      expect(find.text(l10n.authorDetailEditTitle), findsOneWidget);
      expect(tester.widget<OutlinedTextField>(_nameField()).enabled, isTrue);
      expect(repo.applyEdits, isEmpty);

      repo.lookupError = null;
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(repo.applyEdits, hasLength(1));
      expect(repo.applyEdits.single.$4, [
        (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ]);
    },
  );

  testWidgets('a duplicate-name retry submits its pending URL once', (
    tester,
  ) async {
    final repo = _RecordingAuthorRepository();
    final l10n = await _openDialog(tester, repo);
    await tester.enterText(_nameField(), 'Bob');
    await tester.enterText(_urlField(), 'https://x.com/carol');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();
    expect(find.text(l10n.authorDetailNameDuplicate), findsOneWidget);
    expect(repo.applyEdits, isEmpty);

    await tester.enterText(_nameField(), 'Carol');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(repo.applyEdits, hasLength(1));
    expect(repo.applyEdits.single.$4, [
      (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
    ]);
  });

  testWidgets(
    'transaction failure preserves the draft for a single explicit retry',
    (tester) async {
      final repo = _RecordingAuthorRepository()
        ..writeError = StateError('transaction unavailable');
      final l10n = await _openDialog(tester, repo);
      await tester.enterText(_nameField(), 'Carol');
      await tester.enterText(_urlField(), 'https://x.com/carol');
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();
      expect(repo.applyEdits, hasLength(1));
      expect(find.text('Bad state: transaction unavailable'), findsOneWidget);
      expect(find.text(l10n.authorDetailEditTitle), findsOneWidget);

      repo.writeError = null;
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(repo.applyEdits, hasLength(2));
      expect(repo.applyEdits.last.$4, [
        (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ]);
      expect(find.text(l10n.authorDetailEditTitle), findsNothing);
    },
  );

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
    await tester.enterText(_urlField(), 'https://x.com/carol');
    await tester.tap(find.text(l10n.authorDetailAddLink));
    await tester.pump();
    expect(find.text('https://x.com/carol'), findsOneWidget);

    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(repo.applyEdits, hasLength(1));
    expect(repo.applyEdits.single.$1, 1);
    expect(repo.applyEdits.single.$2, 'Carol');
    expect(repo.applyEdits.single.$3, <int>[7]);
    expect(
      repo.applyEdits.single.$4,
      <({AuthorLinkPlatform platform, String url})>[
        (platform: AuthorLinkPlatform.x, url: 'https://x.com/carol'),
      ],
    );
    expect(find.text(l10n.authorDetailEditTitle), findsNothing);
  });

  testWidgets(
    'empty name and invalid creative url block save with inline errors',
    (WidgetTester tester) async {
      final _RecordingAuthorRepository repo = _RecordingAuthorRepository();
      final AppLocalizations l10n = await _openDialog(tester, repo);

      await tester.enterText(_nameField(), '   ');
      await tester.enterText(_urlField(), 'https://www.pixiv.net/artworks/42');
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(find.text(l10n.authorDetailNameEmpty), findsOneWidget);
      expect(repo.applyEdits, isEmpty);

      await tester.enterText(_nameField(), 'Alice');
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(find.text(l10n.authorDetailInvalidProfileUrl), findsOneWidget);
      expect(repo.applyEdits, isEmpty);
    },
  );

  testWidgets('duplicate display name is rejected before repository write', (
    WidgetTester tester,
  ) async {
    final _RecordingAuthorRepository repo = _RecordingAuthorRepository();
    final AppLocalizations l10n = await _openDialog(tester, repo);

    await tester.enterText(_nameField(), 'Bob');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pumpAndSettle();

    expect(find.text(l10n.authorDetailNameDuplicate), findsOneWidget);
    expect(repo.applyEdits, isEmpty);
  });
}
