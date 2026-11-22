import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/modules/library_browse/library_browse_preferences_overrides.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_image_view.dart';
import 'package:hentai_library/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart' show ProviderScope, Ref;
import 'package:riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../../support/fakes/author_repository_test_fakes.dart';
import '../../../../../../support/pump_localized_app.dart';

const AuthorImageRequest _request = (
  authorId: 1,
  slot: AuthorImageSlot.background,
);

final Uint8List _png = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x02, 0x00,
  0x00, 0x05, 0x00, 0x01, 0xE9, 0xFA, 0xDC, 0xD8, 0x00, 0x00, 0x00, 0x00,
  0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Future<void> _pump(
  WidgetTester tester, {
  Future<Uint8List?> Function()? thumb,
  required Future<Uint8List?> Function() hd,
}) async {
  await pumpLocalizedApp(
    tester,
    overrides: <Override>[
      authorImageThumbnailProvider(_request).overrideWith(
        (Ref ref) => thumb?.call() ?? Future<Uint8List?>.value(null),
      ),
      authorImageProvider(_request).overrideWith((Ref ref) => hd()),
    ],
    home: Scaffold(
      body: SizedBox(
        width: 400,
        height: 140,
        child: AuthorImageView(
          authorId: 1,
          slot: AuthorImageSlot.background,
        ),
      ),
    ),
  );
  await tester.pump();
}

class _UploadedAuthorRepository extends EmptyAuthorRepository {
  AuthorImageSource avatarSource = AuthorImageSource.userUploaded;
  int loads = 0;

  @override
  Future<AuthorDetail?> getDetail({
    required int authorId,
    required bool showR18,
  }) async {
    return AuthorDetail(
      id: authorId,
      name: 'Alice',
      verified: true,
      links: const <AuthorLink>[],
      tags: const <AuthorFacetCount>[],
      parodies: const <AuthorFacetCount>[],
      characters: const <AuthorFacetCount>[],
      topComics: const <AuthorTopComic>[],
      comicCount: 0,
      image: (
        avatarSource: avatarSource,
        backgroundSource: AuthorImageSource.none,
      ),
    );
  }

  @override
  Future<Uint8List?> loadImage({
    required int authorId,
    required AuthorImageSlot slot,
  }) async {
    loads += 1;
    return _png;
  }

  @override
  Future<Uint8List?> loadImageThumbnail({
    required int authorId,
    required AuthorImageSlot slot,
  }) async {
    return _png;
  }
}

void main() {
  testWidgets('shows nothing while thumb and hd are pending', (
    WidgetTester tester,
  ) async {
    await _pump(
      tester,
      thumb: () => Completer<Uint8List?>().future,
      hd: () => Completer<Uint8List?>().future,
    );

    expect(find.byKey(AuthorImageView.thumbnailImageKey), findsNothing);
    expect(find.byKey(AuthorImageView.hdImageKey), findsNothing);
  });

  testWidgets('shows thumbnail while hd is pending then overlays hd', (
    WidgetTester tester,
  ) async {
    final Completer<Uint8List?> hd = Completer<Uint8List?>();
    await _pump(tester, thumb: () async => _png, hd: () => hd.future);

    expect(find.byKey(AuthorImageView.thumbnailImageKey), findsOneWidget);
    expect(find.byKey(AuthorImageView.hdImageKey), findsNothing);

    hd.complete(_png);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(AuthorImageView.hdImageKey), findsOneWidget);
  });

  testWidgets('overlays hd image once ready', (WidgetTester tester) async {
    await _pump(tester, hd: () async => _png);

    expect(find.byKey(AuthorImageView.hdImageKey), findsOneWidget);
  });

  testWidgets('shows nothing when hd image fails', (WidgetTester tester) async {
    await _pump(tester, hd: () async => throw StateError('boom'));

    expect(find.byKey(AuthorImageView.hdImageKey), findsNothing);
  });

  testWidgets('keeps previous hd bytes when refresh fails', (
    WidgetTester tester,
  ) async {
    int loads = 0;
    await _pump(
      tester,
      hd: () async {
        loads += 1;
        if (loads == 1) {
          return _png;
        }
        throw StateError('refresh failed');
      },
    );
    expect(find.byKey(AuthorImageView.hdImageKey), findsOneWidget);

    final BuildContext context = tester.element(find.byType(AuthorImageView));
    ProviderScope.containerOf(context).invalidate(authorImageProvider(_request));
    await tester.pump();
    await tester.pump();

    expect(loads, 2);
    expect(find.byKey(AuthorImageView.hdImageKey), findsOneWidget);
  });

  testWidgets('shows nothing when no hd image exists', (
    WidgetTester tester,
  ) async {
    await _pump(tester, hd: () async => null);

    expect(find.byKey(AuthorImageView.hdImageKey), findsNothing);
  });

  testWidgets('stops loading when slot is cleared then reloads on upload', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _UploadedAuthorRepository repo = _UploadedAuthorRepository();
    await pumpLocalizedApp(
      tester,
      overrides: <Override>[
        ...libraryBrowsePreferencesOverrides(),
        authorRepoProvider.overrideWithValue(repo),
      ],
      home: const Scaffold(
        body: SizedBox(
          width: 400,
          height: 140,
          child: AuthorImageView(authorId: 1, slot: AuthorImageSlot.avatar),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(repo.loads, 1);
    expect(find.byKey(AuthorImageView.hdImageKey), findsOneWidget);

    repo.avatarSource = AuthorImageSource.none;
    ProviderScope.containerOf(tester.element(find.byType(AuthorImageView)))
        .invalidate(authorDetailProvider(1));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byKey(AuthorImageView.hdImageKey), findsNothing);

    repo.avatarSource = AuthorImageSource.userUploaded;
    ProviderScope.containerOf(tester.element(find.byType(AuthorImageView)))
        .invalidate(authorDetailProvider(1));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(repo.loads, 2);
    expect(find.byKey(AuthorImageView.hdImageKey), findsOneWidget);
  });
}
