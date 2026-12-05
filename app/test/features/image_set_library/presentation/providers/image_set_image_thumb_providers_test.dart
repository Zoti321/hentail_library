import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_state.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:test/test.dart';

void main() {
  const ImageSetImageThumbKey key = (
    libraryId: 'lib-1',
    imageSetImageId: 'img-1',
  );
  final Uint8List bytes = Uint8List.fromList(<int>[1, 2, 3]);

  test(
    'stays Loading when ensure returns null (no AsyncData null terminal)',
    () async {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          imageSetFindImageThumbQueryProvider.overrideWithValue(
            (String id) async => null,
          ),
          imageSetEnsureImageThumbQueryProvider.overrideWithValue(
            ({
              required String libraryId,
              required String imageSetImageId,
              required ThumbnailPriority priority,
            }) async => null,
          ),
          imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
            () => const Stream<ImageSetImageThumbEvent>.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final ProviderSubscription<ImageSetImageThumbState> sub = container
          .listen(imageSetImageThumbProvider(key), (_, _) {});
      addTearDown(sub.close);

      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(imageSetImageThumbProvider(key)),
        isA<ImageSetImageThumbLoading>(),
      );
    },
  );

  test('find-first skips ensure when thumb already stored', () async {
    var ensureCalls = 0;
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        imageSetFindImageThumbQueryProvider.overrideWithValue(
          (String id) async => bytes,
        ),
        imageSetEnsureImageThumbQueryProvider.overrideWithValue(({
          required String libraryId,
          required String imageSetImageId,
          required ThumbnailPriority priority,
        }) async {
          ensureCalls += 1;
          return null;
        }),
        imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
          () => const Stream<ImageSetImageThumbEvent>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);

    final ProviderSubscription<ImageSetImageThumbState> sub = container.listen(
      imageSetImageThumbProvider(key),
      (_, _) {},
    );
    addTearDown(sub.close);

    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(imageSetImageThumbProvider(key)),
      isA<ImageSetImageThumbLoaded>(),
    );
    expect(ensureCalls, 0);
  });

  test('Ready event refreshes active provider without remount', () async {
    final StreamController<ImageSetImageThumbEvent> events =
        StreamController<ImageSetImageThumbEvent>.broadcast();
    addTearDown(events.close);

    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        imageSetFindImageThumbQueryProvider.overrideWithValue(
          (String id) async => null,
        ),
        imageSetEnsureImageThumbQueryProvider.overrideWithValue(
          ({
            required String libraryId,
            required String imageSetImageId,
            required ThumbnailPriority priority,
          }) async => null,
        ),
        imageSetWatchImageThumbEventsQueryProvider.overrideWithValue(
          () => events.stream,
        ),
      ],
    );
    addTearDown(container.dispose);

    // Mount coordinator before tiles (mirrors comic composition watch).
    final ProviderSubscription<int> coordSub = container.listen(
      imageSetImageThumbEventCoordinatorProvider,
      (_, _) {},
    );
    addTearDown(coordSub.close);

    final ProviderSubscription<ImageSetImageThumbState> sub = container.listen(
      imageSetImageThumbProvider(key),
      (_, _) {},
    );
    addTearDown(sub.close);

    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(imageSetImageThumbProvider(key)),
      isA<ImageSetImageThumbLoading>(),
    );

    events.add(
      ImageSetImageThumbReady(imageSetImageId: 'img-1', thumbnail: bytes),
    );
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(
      container.read(imageSetImageThumbCacheProvider('img-1')),
      bytes,
      reason: 'coordinator should write session cache on Ready',
    );

    final ImageSetImageThumbState state = container.read(
      imageSetImageThumbProvider(key),
    );
    expect(state, isA<ImageSetImageThumbLoaded>());
    expect((state as ImageSetImageThumbLoaded).bytes, bytes);
  });
}
