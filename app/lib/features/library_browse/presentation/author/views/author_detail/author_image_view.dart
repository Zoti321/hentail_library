import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/image/image_decode_cache_size.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Author image：用户上传高清图就绪后淡入；未设置时由外层占位。
class AuthorImageView extends ConsumerWidget {
  const AuthorImageView({
    super.key,
    required this.authorId,
    required this.slot,
    this.alignment = Alignment.center,
  });

  static const Key hdImageKey = ValueKey<String>('author-image-hd');

  final int authorId;
  final AuthorImageSlot slot;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Uint8List?> asyncHd = ref.watch(
      authorImageProvider((authorId: authorId, slot: slot)),
    );
    final Uint8List? hd = asyncHd.value;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final ImageDecodeCacheSize cacheSize = decodeCacheSizeForContext(
          context,
          logicalWidth: constraints.maxWidth,
          logicalHeight: constraints.maxHeight,
        );
        if (hd == null || hd.isEmpty) {
          return const SizedBox.shrink();
        }
        return Image.memory(
          hd,
          key: hdImageKey,
          fit: BoxFit.cover,
          alignment: alignment,
          cacheWidth: cacheSize.cacheWidth,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder:
              (
                BuildContext context,
                Widget child,
                int? frame,
                bool wasSynchronouslyLoaded,
              ) {
                if (wasSynchronouslyLoaded) {
                  return child;
                }
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: motionDurationOf(
                    context,
                    const Duration(milliseconds: 200),
                  ),
                  curve: Curves.easeOutCubic,
                  child: child,
                );
              },
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stack) =>
                  const SizedBox.shrink(),
        );
      },
    );
  }
}
