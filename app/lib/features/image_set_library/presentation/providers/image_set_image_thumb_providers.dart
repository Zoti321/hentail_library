import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_repository.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'image_set_image_thumb_providers.g.dart';

/// Soft cap for keep-alive preview JPEG bytes retained after thumb providers dispose.
const int kImageSetImageThumbCacheMaxEntries = 160;

typedef ImageSetImageThumbKey = ({String libraryId, String imageSetImageId});

typedef ImageSetEnsureImageThumbQuery =
    Future<Uint8List?> Function({
      required String libraryId,
      required String imageSetImageId,
      required ThumbnailPriority priority,
    });

typedef ImageSetFindImageThumbQuery =
    Future<Uint8List?> Function(String imageSetImageId);

final Provider<ImageSetEnsureImageThumbQuery>
imageSetEnsureImageThumbQueryProvider = requiredProvider(
  'imageSetEnsureImageThumbQueryProvider',
);

final Provider<ImageSetFindImageThumbQuery>
imageSetFindImageThumbQueryProvider = requiredProvider(
  'imageSetFindImageThumbQueryProvider',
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

/// Detail-grid preview bytes for one Image set image (ensure + session LRU).
final imageSetImageThumbBytesProvider = FutureProvider.autoDispose
    .family<Uint8List?, ImageSetImageThumbKey>((
      Ref ref,
      ImageSetImageThumbKey key,
    ) async {
      final Uint8List? cached = ref.read(
        imageSetImageThumbCacheProvider(key.imageSetImageId),
      );
      if (cached != null && cached.isNotEmpty) {
        return cached;
      }
      final Uint8List? ensured = await ref
          .read(imageSetEnsureImageThumbQueryProvider)(
            libraryId: key.libraryId,
            imageSetImageId: key.imageSetImageId,
            priority: ThumbnailPriority.high,
          );
      if (ensured != null && ensured.isNotEmpty) {
        if (!ref.mounted) {
          return ensured;
        }
        ref
            .read(
              imageSetImageThumbCacheProvider(key.imageSetImageId).notifier,
            )
            .set(ensured);
        return ensured;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!ref.mounted) {
        return null;
      }
      final Uint8List? found = await ref.read(
        imageSetFindImageThumbQueryProvider,
      )(key.imageSetImageId);
      if (found != null && found.isNotEmpty) {
        if (!ref.mounted) {
          return found;
        }
        ref
            .read(
              imageSetImageThumbCacheProvider(key.imageSetImageId).notifier,
            )
            .set(found);
      }
      return found;
    });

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
