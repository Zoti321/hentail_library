import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hentai_library/shared/ui/image/image_decode_cache_size.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Author image：先显示缩略图，高清就绪后淡入覆盖。
class AuthorImageView extends ConsumerStatefulWidget {
  const AuthorImageView({
    super.key,
    required this.authorId,
    required this.slot,
    this.alignment = Alignment.center,
  });

  static const Key thumbnailImageKey = ValueKey<String>('author-image-thumb');
  static const Key hdImageKey = ValueKey<String>('author-image-hd');

  final int authorId;
  final AuthorImageSlot slot;
  final AlignmentGeometry alignment;

  @override
  ConsumerState<AuthorImageView> createState() => _AuthorImageViewState();
}

class _AuthorImageViewState extends ConsumerState<AuthorImageView> {
  bool _reportedThumbError = false;
  bool _reportedHdError = false;

  void _reportOnce({
    required bool alreadyReported,
    required void Function(bool) markReported,
    required Object error,
  }) {
    if (alreadyReported) {
      return;
    }
    markReported(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      showErrorSnackbar(context, error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AuthorImageRequest request = (
      authorId: widget.authorId,
      slot: widget.slot,
    );
    final AsyncValue<Uint8List?> asyncThumb = ref.watch(
      authorImageThumbnailProvider(request),
    );
    final AsyncValue<Uint8List?> asyncHd = ref.watch(
      authorImageProvider(request),
    );
    if (asyncThumb.hasError) {
      _reportOnce(
        alreadyReported: _reportedThumbError,
        markReported: (bool v) => _reportedThumbError = v,
        error: asyncThumb.error!,
      );
    } else {
      _reportedThumbError = false;
    }
    if (asyncHd.hasError) {
      _reportOnce(
        alreadyReported: _reportedHdError,
        markReported: (bool v) => _reportedHdError = v,
        error: asyncHd.error!,
      );
    } else {
      _reportedHdError = false;
    }
    final Uint8List? thumb = asyncThumb.value;
    final Uint8List? hd = asyncHd.value;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final ImageDecodeCacheSize cacheSize = decodeCacheSizeForContext(
          context,
          logicalWidth: constraints.maxWidth,
          logicalHeight: constraints.maxHeight,
        );
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (thumb != null && thumb.isNotEmpty)
              Image.memory(
                thumb,
                key: AuthorImageView.thumbnailImageKey,
                fit: BoxFit.cover,
                alignment: widget.alignment,
                cacheWidth: cacheSize.cacheWidth,
                gaplessPlayback: true,
                filterQuality: widget.slot == AuthorImageSlot.background
                    ? FilterQuality.medium
                    : FilterQuality.low,
                errorBuilder:
                    (BuildContext context, Object error, StackTrace? stack) {
                      _reportOnce(
                        alreadyReported: _reportedThumbError,
                        markReported: (bool v) => _reportedThumbError = v,
                        error: context.l10n.authorDetailImageReadFailed,
                      );
                      return const SizedBox.shrink();
                    },
              ),
            if (hd != null && hd.isNotEmpty)
              Image.memory(
                hd,
                key: AuthorImageView.hdImageKey,
                fit: BoxFit.cover,
                alignment: widget.alignment,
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
                    (BuildContext context, Object error, StackTrace? stack) {
                      _reportOnce(
                        alreadyReported: _reportedHdError,
                        markReported: (bool v) => _reportedHdError = v,
                        error: context.l10n.authorDetailImageReadFailed,
                      );
                      return const SizedBox.shrink();
                    },
              ),
          ],
        );
      },
    );
  }
}
