import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_repository.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_state.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'image_set_image_thumb_providers.g.dart';

/// Soft cap for keep-alive preview JPEG bytes retained after thumb providers dispose.
const int kImageSetImageThumbCacheMaxEntries = 160;

/// Soft timeout when ensure returns null and no Ready event arrives.
const Duration kImageSetImageThumbPendingTimeout = Duration(seconds: 30);

typedef ImageSetImageThumbKey = ({String libraryId, String imageSetImageId});

/// libraryId for active thumb family members (Ready events only carry image id).
/// Module map avoids Riverpod life-cycle Ref restrictions on bind/unbind.
final Map<String, String> _activeImageSetImageThumbLibraries = <String, String>{};

typedef ImageSetEnsureImageThumbQuery =
    Future<Uint8List?> Function({
      required String libraryId,
      required String imageSetImageId,
      required ThumbnailPriority priority,
    });

typedef ImageSetFindImageThumbQuery =
    Future<Uint8List?> Function(String imageSetImageId);

typedef ImageSetWatchImageThumbEventsQuery =
    Stream<ImageSetImageThumbEvent> Function();

final Provider<ImageSetEnsureImageThumbQuery>
imageSetEnsureImageThumbQueryProvider = requiredProvider(
  'imageSetEnsureImageThumbQueryProvider',
);

final Provider<ImageSetFindImageThumbQuery>
imageSetFindImageThumbQueryProvider = requiredProvider(
  'imageSetFindImageThumbQueryProvider',
);

final Provider<ImageSetWatchImageThumbEventsQuery>
imageSetWatchImageThumbEventsQueryProvider = requiredProvider(
  'imageSetWatchImageThumbEventsQueryProvider',
);

@Riverpod(keepAlive: true)
class ImageSetImageThumbLru extends _$ImageSetImageThumbLru {
  final LinkedHashSet<String> _order = LinkedHashSet<String>();

  @override
  void build() {}

  void touch(String imageSetImageId) {
    _order.remove(imageSetImageId);
    _order.add(imageSetImageId);
    _evictOverflow();
  }

  void remove(String imageSetImageId) {
    _order.remove(imageSetImageId);
  }

  void _evictOverflow() {
    while (_order.length > kImageSetImageThumbCacheMaxEntries) {
      final String? oldest = _order.isEmpty ? null : _order.first;
      if (oldest == null) {
        return;
      }
      _order.remove(oldest);
      ref
          .read(imageSetImageThumbCacheProvider(oldest).notifier)
          .clear(notifyLru: false);
    }
  }
}

@Riverpod(keepAlive: true)
class ImageSetImageThumbCache extends _$ImageSetImageThumbCache {
  @override
  Uint8List? build(String imageSetImageId) => null;

  void set(Uint8List bytes) {
    state = bytes;
    ref.read(imageSetImageThumbLruProvider.notifier).touch(imageSetImageId);
  }

  void clear({bool notifyLru = true}) {
    state = null;
    if (notifyLru) {
      ref.read(imageSetImageThumbLruProvider.notifier).remove(imageSetImageId);
    }
  }
}

/// Per–image preview: Loading until find/ensure/Ready; never terminalizes on null.
@Riverpod()
class ImageSetImageThumb extends _$ImageSetImageThumb {
  bool _loadInFlight = false;
  Timer? _pendingTimeout;

  @override
  ImageSetImageThumbState build(ImageSetImageThumbKey key) {
    _activeImageSetImageThumbLibraries[key.imageSetImageId] = key.libraryId;
    ref.onDispose(() {
      _pendingTimeout?.cancel();
      _pendingTimeout = null;
      _activeImageSetImageThumbLibraries.remove(key.imageSetImageId);
    });
    // Mount keepAlive coordinator without watching (avoids rebuild/unbind races).
    ref.read(imageSetImageThumbEventCoordinatorProvider);
    final Uint8List? cached = ref.read(
      imageSetImageThumbCacheProvider(key.imageSetImageId),
    );
    if (cached != null && cached.isNotEmpty) {
      return ImageSetImageThumbLoaded(cached);
    }
    unawaited(Future<void>.microtask(ensureLoaded));
    return const ImageSetImageThumbLoading();
  }

  void setReady(Uint8List bytes) {
    _pendingTimeout?.cancel();
    _pendingTimeout = null;
    ref
        .read(imageSetImageThumbCacheProvider(key.imageSetImageId).notifier)
        .set(bytes);
    state = ImageSetImageThumbLoaded(bytes);
  }

  void ensureLoaded() {
    if (state is ImageSetImageThumbLoaded) {
      return;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loadInFlight) {
      return;
    }
    if (state is ImageSetImageThumbLoaded) {
      return;
    }
    state = const ImageSetImageThumbLoading();
    _loadInFlight = true;
    try {
      final ImageSetFindImageThumbQuery find = ref.read(
        imageSetFindImageThumbQueryProvider,
      );
      final Uint8List? found = await find(key.imageSetImageId);
      if (!ref.mounted) {
        return;
      }
      if (found != null && found.isNotEmpty) {
        setReady(found);
        return;
      }

      final Uint8List? ensured = await ref
          .read(imageSetEnsureImageThumbQueryProvider)(
            libraryId: key.libraryId,
            imageSetImageId: key.imageSetImageId,
            priority: ThumbnailPriority.high,
          );
      if (!ref.mounted) {
        return;
      }
      if (ensured != null && ensured.isNotEmpty) {
        setReady(ensured);
        return;
      }
      // Still queued: stay Loading until Ready event (or soft timeout → Error).
      _armPendingTimeout();
    } on Object catch (error) {
      if (!ref.mounted) {
        return;
      }
      state = ImageSetImageThumbFailed(cause: error);
    } finally {
      _loadInFlight = false;
    }
  }

  void _armPendingTimeout() {
    _pendingTimeout?.cancel();
    _pendingTimeout = Timer(kImageSetImageThumbPendingTimeout, () {
      if (!ref.mounted) {
        return;
      }
      if (state is ImageSetImageThumbLoading) {
        state = const ImageSetImageThumbFailed();
      }
    });
  }
}

@Riverpod(keepAlive: true)
class ImageSetImageThumbEventCoordinator
    extends _$ImageSetImageThumbEventCoordinator {
  StreamSubscription<ImageSetImageThumbEvent>? _subscription;

  @override
  int build() {
    ref.onDispose(() {
      unawaited(_subscription?.cancel());
      _subscription = null;
    });
    unawaited(_subscription?.cancel());
    _subscription = ref
        .read(imageSetWatchImageThumbEventsQueryProvider)()
        .listen(_onEvent);
    return 0;
  }

  void _onEvent(ImageSetImageThumbEvent event) {
    switch (event) {
      case ImageSetImageThumbReady(
        :final String imageSetImageId,
        :final Uint8List? thumbnail,
      ):
        unawaited(_onReady(imageSetImageId, thumbnail));
    }
  }

  Future<void> _onReady(String imageSetImageId, Uint8List? embedded) async {
    try {
      Uint8List? bytes = embedded;
      if (bytes == null || bytes.isEmpty) {
        bytes = await ref.read(imageSetFindImageThumbQueryProvider)(
          imageSetImageId,
        );
      }
      if (bytes == null || bytes.isEmpty || !ref.mounted) {
        return;
      }
      ref
          .read(imageSetImageThumbCacheProvider(imageSetImageId).notifier)
          .set(bytes);
      final String? libraryId =
          _activeImageSetImageThumbLibraries[imageSetImageId];
      if (libraryId == null) {
        // No visible tile for this image; cache only (avoid creating notifiers).
        return;
      }
      final ImageSetImageThumbKey key = (
        libraryId: libraryId,
        imageSetImageId: imageSetImageId,
      );
      // Active map = a tile mounted this family; `.exists` on record keys is flaky.
      // ignore: riverpod_lint/only_use_keep_alive_inside_keep_alive
      ref.read(imageSetImageThumbProvider(key).notifier).setReady(bytes);
    } on Object {
      // Event delivery must not crash the coordinator.
    }
  }
}

ImageSetEnsureImageThumbQuery bindImageSetEnsureImageThumb(
  ImageSetRepository repository,
) {
  return ({
    required String libraryId,
    required String imageSetImageId,
    required ThumbnailPriority priority,
  }) => repository.ensureImageThumb(
    libraryId: libraryId,
    imageSetImageId: imageSetImageId,
    priority: priority,
  );
}

ImageSetFindImageThumbQuery bindImageSetFindImageThumb(
  ImageSetRepository repository,
) {
  return repository.findImageThumb;
}

ImageSetWatchImageThumbEventsQuery bindImageSetWatchImageThumbEvents(
  ImageSetRepository repository,
) {
  return repository.watchImageThumbEvents;
}
