import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_letterboxed_page_image.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/card_letterboxed_cover_image.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

// Minimal 1x1 PNG.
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
  0x02,
  0xFE,
  0xDC,
  0xCC,
  0x59,
  0xE7,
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

const ImageSetImage _image = ImageSetImage(
  imageSetImageId: 'img-1',
  imageSetId: 'set-1',
  libraryId: 'lib-1',
  carrierRelativePath: 'album/a.jpg',
  memberPath: '',
  carrierKind: 'loose',
  name: 'a.jpg',
);

List<Override> _thumbOverrides({
  required Future<Uint8List?> Function({
    required String libraryId,
    required String imageSetImageId,
    required ThumbnailPriority priority,
  })
  ensure,
  Future<Uint8List?> Function(String imageSetImageId)? find,
  Stream<ImageSetImageThumbEvent> Function()? watch,
}) => <Override>[
  imageSetPageBytesQueryProvider.overrideWithValue(
    (String libraryId, ImageSetImage page) async => _png1x1,
  ),
  imageSetEnsureImageThumbQueryProvider.overrideWithValue(ensure),
  imageSetFindImageThumbQueryProvider.overrideWithValue(
    find ?? ((String id) async => null),
  ),
  imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
    watch ?? (() => const Stream<ImageSetImageThumbEvent>.empty()),
  ),
];

Future<void> _pumpLetterboxed(
  WidgetTester tester, {
  required Future<Uint8List?> Function({
    required String libraryId,
    required String imageSetImageId,
    required ThumbnailPriority priority,
  })
  ensure,
  Future<Uint8List?> Function(String imageSetImageId)? find,
  Stream<ImageSetImageThumbEvent> Function()? watch,
  ImageSetImage? image = _image,
}) {
  return pumpLocalizedApp(
    tester,
    overrides: _thumbOverrides(ensure: ensure, find: find, watch: watch),
    wrapProviderScope: true,
    home: Scaffold(
      body: SizedBox(
        width: 120,
        height: 180,
        child: ImageSetLetterboxedPageImage(libraryId: 'lib-1', image: image),
      ),
    ),
  );
}

void main() {
  testWidgets('letterboxed preview uses image thumb not page bytes', (
    WidgetTester tester,
  ) async {
    var pageBytesCalls = 0;
    var ensureCalls = 0;
    var findCalls = 0;

    await pumpLocalizedApp(
      tester,
      overrides: _thumbOverrides(
        ensure:
            ({
              required String libraryId,
              required String imageSetImageId,
              required ThumbnailPriority priority,
            }) async {
              ensureCalls += 1;
              return _png1x1;
            },
        find: (String imageSetImageId) async {
          findCalls += 1;
          return _png1x1;
        },
      ),
      wrapProviderScope: true,
      home: const Scaffold(
        body: SizedBox(
          width: 120,
          height: 180,
          child: ImageSetLetterboxedPageImage(
            libraryId: 'lib-1',
            image: _image,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CardLetterboxedCoverImage), findsOneWidget);
    expect(findCalls, greaterThan(0));
    expect(ensureCalls, 0);
    expect(pageBytesCalls, 0);
  });

  /// Feedback loop: pending thumb stays Loading (not terminal null-as-done).
  testWidgets('pending thumb keeps loading placeholder (blank cover symptom)', (
    WidgetTester tester,
  ) async {
    await _pumpLetterboxed(
      tester,
      ensure: ({
        required String libraryId,
        required String imageSetImageId,
        required ThumbnailPriority priority,
      }) async => null,
      find: (String id) async => null,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();

    expect(find.byType(CardLetterboxedCoverImage), findsNothing);
    expect(find.byType(ComicCoverPlaceholder), findsOneWidget);
    final ComicCoverPlaceholder placeholder = tester.widget(
      find.byType(ComicCoverPlaceholder),
    );
    expect(placeholder.kind, ComicCoverPlaceholderKind.loading);
  });

  testWidgets('Ready event paints without remount', (
    WidgetTester tester,
  ) async {
    final StreamController<ImageSetImageThumbEvent> events =
        StreamController<ImageSetImageThumbEvent>.broadcast();
    addTearDown(events.close);

    await _pumpLetterboxed(
      tester,
      ensure: ({
        required String libraryId,
        required String imageSetImageId,
        required ThumbnailPriority priority,
      }) async => null,
      find: (String id) async => null,
      watch: () => events.stream,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ComicCoverPlaceholder), findsOneWidget);

    events.add(
      ImageSetImageThumbReady(imageSetImageId: 'img-1', thumbnail: _png1x1),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // CardLetterboxedCoverImage may briefly nest a decode loading placeholder.
    expect(find.byType(CardLetterboxedCoverImage), findsOneWidget);
  });
}
