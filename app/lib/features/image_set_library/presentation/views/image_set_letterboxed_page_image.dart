import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_image_thumb_providers.dart';
import 'package:hentai_library/shared/ui/models/comic_cover_source.dart';
import 'package:hentai_library/shared/ui/widgets/element/image/card_letterboxed_cover_image.dart';

/// Fixed-frame Image set page preview: letterbox into the parent box (e.g. 2:3).
///
/// Prefer this over [ImageSetImageTile] whenever the parent already owns aspect
/// (catalog cards, Artwork detail cover / page grid). Nested natural-aspect
/// tiles overflow tall images inside a 2:3 frame.
///
/// Loads persisted preview JPEG (ADR-0080), not full page bytes.
class ImageSetLetterboxedPageImage extends ConsumerWidget {
  const ImageSetLetterboxedPageImage({
    super.key,
    required this.libraryId,
    required this.image,
    this.variant = ComicCoverPlaceholderVariant.card,
  });

  final String libraryId;

  /// Null while the catalog row is unresolved → no-cover placeholder.
  final ImageSetImage? image;
  final ComicCoverPlaceholderVariant variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ImageSetImage? page = image;
    if (page == null) {
      return ComicCoverPlaceholder(
        variant: variant,
        kind: ComicCoverPlaceholderKind.noCover,
      );
    }

    final AsyncValue<Uint8List?> bytes = ref.watch(
      imageSetImageThumbBytesProvider((
        libraryId: libraryId,
        imageSetImageId: page.imageSetImageId,
      )),
    );
    return bytes.when(
      data: (Uint8List? data) {
        if (data == null || data.isEmpty) {
          return ComicCoverPlaceholder(
            variant: variant,
            kind: ComicCoverPlaceholderKind.loading,
          );
        }
        return CardLetterboxedCoverImage(
          cover: ComicCoverSource.bytes(data),
        );
      },
      loading: () => ComicCoverPlaceholder(
        variant: variant,
        kind: ComicCoverPlaceholderKind.loading,
      ),
      error: (Object _, StackTrace _) => ComicCoverPlaceholder(
        variant: variant,
        kind: ComicCoverPlaceholderKind.error,
      ),
    );
  }
}
