import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_links.dart';
import 'package:hentai_library/features/library_browse/presentation/author/widgets/fanbox_brand_icon.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/author_link_providers.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:simple_icons/simple_icons.dart';

import '../../../../../../support/fakes/author_repository_test_fakes.dart';
import '../../../../../../support/pump_localized_app.dart';

const _url = 'https://example.com/artist?id=42#gallery';
const _hostLabel = 'example.com';

AuthorDetail _detailWith(List<AuthorLink> links) => AuthorDetail(
  id: 1,
  name: 'Alice',
  verified: false,
  links: links,
  tags: const [],
  parodies: const [],
  characters: const [],
  topComics: const [],
  comicCount: 0,
  image: (
    avatarSource: AuthorImageSource.none,
    backgroundSource: AuthorImageSource.none,
  ),
);

const _detail = AuthorDetail(
  id: 1,
  name: 'Alice',
  verified: false,
  links: [
    (
      id: 7,
      platform: AuthorLinkPlatform.other,
      url: _url,
      sortKey: 0,
    ),
  ],
  tags: [],
  parodies: [],
  characters: [],
  topComics: [],
  comicCount: 0,
  image: (
    avatarSource: AuthorImageSource.none,
    backgroundSource: AuthorImageSource.none,
  ),
);

void main() {
  testWidgets('rendering is inert and a click opens the exact URL once', (
    tester,
  ) async {
    final response = Completer<void>();
    final calls = <String>[];
    final l10n = await _pumpLinks(tester, (url) {
      calls.add(url);
      return response.future;
    });
    expect(find.text(_hostLabel), findsOneWidget);
    expect(calls, isEmpty);

    await tester.tap(find.text(_hostLabel));
    await tester.pump();
    expect(calls, [_url]);
    response.complete();
    await tester.pumpAndSettle();
    expect(calls, [_url]);
    expect(find.text(l10n.authorDetailOpenLinkFailed), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'opening failures show the localized message without technical details',
    (tester) async {
      final calls = <String>[];
      final l10n = await _pumpLinks(tester, (url) async {
        calls.add(url);
        throw StateError('private-platform-failure');
      });
      await tester.tap(find.text(_hostLabel));
      await tester.pumpAndSettle();
      expect(calls, [_url]);
      expect(find.text(l10n.authorDetailOpenLinkFailed), findsOneWidget);
      expect(find.textContaining('private-platform-failure'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a late opening failure after unmount does not show feedback', (
    tester,
  ) async {
    final response = Completer<void>();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    final calls = <String>[];
    final l10n = await _pumpLinks(tester, (url) {
      calls.add(url);
      return response.future;
    }, visible: visible);
    await tester.tap(find.text(_hostLabel));
    await tester.pump();
    expect(calls, [_url]);
    visible.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(AuthorDetailLinks), findsNothing);

    response.completeError(StateError('private-platform-failure'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.authorDetailOpenLinkFailed), findsNothing);
    expect(find.textContaining('private-platform-failure'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creative platforms use brand icons; Other stays generic globe', (
    tester,
  ) async {
    await _pumpLinks(
      tester,
      (_) async {},
      detail: _detailWith(<AuthorLink>[
        (
          id: 1,
          platform: AuthorLinkPlatform.pixiv,
          url: 'https://www.pixiv.net/users/1',
          sortKey: 0,
        ),
        (
          id: 2,
          platform: AuthorLinkPlatform.x,
          url: 'https://x.com/alice',
          sortKey: 1,
        ),
        (
          id: 3,
          platform: AuthorLinkPlatform.patreon,
          url: 'https://www.patreon.com/c/alice',
          sortKey: 2,
        ),
        (
          id: 4,
          platform: AuthorLinkPlatform.fanbox,
          url: 'https://alice.fanbox.cc/',
          sortKey: 3,
        ),
        (
          id: 5,
          platform: AuthorLinkPlatform.discord,
          url: 'https://discord.com/users/1',
          sortKey: 4,
        ),
        (
          id: 6,
          platform: AuthorLinkPlatform.other,
          url: 'https://example.com/me',
          sortKey: 5,
        ),
      ]),
    );

    expect(find.byIcon(SimpleIcons.pixiv), findsOneWidget);
    expect(find.byIcon(SimpleIcons.x), findsOneWidget);
    expect(find.byIcon(SimpleIcons.patreon), findsOneWidget);
    expect(find.byType(FanboxBrandIcon), findsOneWidget);
    expect(find.byIcon(SimpleIcons.discord), findsOneWidget);
    expect(find.byIcon(LucideIcons.globe), findsOneWidget);
    expect(find.byIcon(LucideIcons.palette), findsNothing);
  });

  testWidgets('chip delete uses AuthorDetailCommands seam; no in-place URL edit', (
    tester,
  ) async {
    final repo = _RecordingAuthorRepository();
    await pumpLocalizedApp(
      tester,
      overrides: [
        openAuthorLinkCommandProvider.overrideWithValue((_) async {}),
        authorRepoProvider.overrideWithValue(repo),
      ],
      home: Scaffold(
        body: AuthorDetailLinks(
          detail: _detailWith(<AuthorLink>[
            (
              id: 42,
              platform: AuthorLinkPlatform.pixiv,
              url: 'https://www.pixiv.net/users/42',
              sortKey: 0,
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(M3EIcons.close), findsOneWidget);
    expect(find.byIcon(Icons.edit), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);

    await tester.tap(find.byIcon(M3EIcons.close));
    await tester.pumpAndSettle();
    expect(repo.deletedLinks, <(int, int)>[(1, 42)]);
  });
}

class _RecordingAuthorRepository extends EmptyAuthorRepository {
  final List<(int, int)> deletedLinks = <(int, int)>[];

  @override
  Future<void> deleteLink({required int authorId, required int linkId}) async {
    deletedLinks.add((authorId, linkId));
  }
}

Future<AppLocalizations> _pumpLinks(
  WidgetTester tester,
  Future<void> Function(String) open, {
  ValueNotifier<bool>? visible,
  AuthorDetail detail = _detail,
}) async {
  final links = AuthorDetailLinks(detail: detail);
  await pumpLocalizedApp(
    tester,
    overrides: [openAuthorLinkCommandProvider.overrideWithValue(open)],
    home: Scaffold(
      body: visible == null
          ? links
          : ValueListenableBuilder<bool>(
              valueListenable: visible,
              child: links,
              builder: (_, show, child) =>
                  show ? child! : const SizedBox.shrink(),
            ),
    ),
  );
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byType(Scaffold)));
}
