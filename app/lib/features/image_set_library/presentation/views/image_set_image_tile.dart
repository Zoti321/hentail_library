import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/shared/ui/image/catalog_image_filter_quality.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Fallback aspect while catalog dimensions are unknown.
const double kImageSetGalleryFallbackAspectRatio = 2 / 3;

/// Page bytes plus the aspect locked before paint (anti-jitter).
typedef ImageSetGalleryPageLayout = ({Uint8List bytes, double aspectRatio});

/// Catalog aspect for gallery reservation: known dims, else fallback 2:3.
double imageSetGalleryCatalogAspectRatioOf(ImageSetImage image) {
  final int? width = image.width;
  final int? height = image.height;
  if (width != null && height != null && width > 0 && height > 0) {
    return width / height;
  }
  return kImageSetGalleryFallbackAspectRatio;
}

/// Resolves display aspect from [bytes]: header peek, else codec probe.
Future<double> imageSetGalleryAspectRatioOf(Uint8List bytes) async {
  final Size? peeked = peekCoverImageSize(bytes);
  if (peeked != null && peeked.width > 0 && peeked.height > 0) {
    return peeked.width / peeked.height;
  }
  final ui.Codec codec = await ui.instantiateImageCodec(bytes);
  final ui.FrameInfo frame = await codec.getNextFrame();
  try {
    final int width = frame.image.width;
    final int height = frame.image.height;
    if (width <= 0 || height <= 0) {
      return kImageSetGalleryFallbackAspectRatio;
    }
    return width / height;
  } finally {
    frame.image.dispose();
  }
}

/// Bytes + locked aspect for one gallery cell (size known before [Image] paints).
final imageSetGalleryPageLayoutProvider = FutureProvider.autoDispose
    .family<ImageSetGalleryPageLayout, ImageSetPageBytesKey>((
      Ref ref,
      ImageSetPageBytesKey key,
    ) async {
      final Uint8List bytes = await ref.watch(
        imageSetPageBytesProvider(key).future,
      );
      final double catalogAspect = imageSetGalleryCatalogAspectRatioOf(
        key.image,
      );
      final bool hasCatalogDims =
          key.image.width != null &&
          key.image.height != null &&
          key.image.width! > 0 &&
          key.image.height! > 0;
      final double aspectRatio = hasCatalogDims
          ? catalogAspect
          : await imageSetGalleryAspectRatioOf(bytes);
      return (bytes: bytes, aspectRatio: aspectRatio);
    });

/// Image set detail gallery cell: catalog-sized skeleton, then page bytes.
class ImageSetImageTile extends ConsumerWidget {
  const ImageSetImageTile({
    super.key,
    required this.libraryId,
    required this.image,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTapDown,
    this.onSelectionChanged,
    this.selected = false,
    this.selectionMode = false,
    this.compactWidth,
  });

  final String libraryId;
  final ImageSetImage image;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapDownCallback? onSecondaryTapDown;
  final ValueChanged<bool>? onSelectionChanged;
  final bool selected;
  final bool selectionMode;

  /// When set, tile uses fixed width; otherwise fills the grid cell.
  final double? compactWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final M3EThemeData theme = M3ETheme.of(context);
    final ImageSetPageBytesKey bytesKey = (libraryId: libraryId, image: image);
    final AsyncValue<ImageSetGalleryPageLayout> layout = ref.watch(
      imageSetGalleryPageLayoutProvider(bytesKey),
    );
    final Color skeletonColor = theme.colorScheme.surfaceContainerHighest;
    final double reservedAspect = imageSetGalleryCatalogAspectRatioOf(image);

    final Widget imageBody;
    if (layout.isLoading) {
      imageBody = AspectRatio(
        aspectRatio: reservedAspect,
        child: ColoredBox(color: skeletonColor),
      );
    } else if (layout.hasError) {
      imageBody = AspectRatio(
        aspectRatio: reservedAspect,
        child: ColoredBox(
          color: skeletonColor,
          child: Icon(
            Icons.broken_image_outlined,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    } else {
      final ImageSetGalleryPageLayout page = layout.requireValue;
      imageBody = AspectRatio(
        aspectRatio: page.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: skeletonColor),
            Image.memory(
              page.bytes,
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
              filterQuality: kCatalogImageFilterQuality,
              errorBuilder:
                  (
                    BuildContext context,
                    Object error,
                    StackTrace? stackTrace,
                  ) => Icon(
                    Icons.broken_image_outlined,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      );
    }

    final Widget cell = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            imageBody,
            if (selectionMode)
              Positioned(
                left: kComicCardSelectionInset,
                top: kComicCardSelectionInset,
                child: M3ECheckbox(
                  value: selected,
                  onChanged: onSelectionChanged == null
                      ? null
                      : (bool? value) {
                          if (value == null) {
                            return;
                          }
                          onSelectionChanged!(value);
                        },
                ),
              ),
          ],
        ),
      ],
    );

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTapDown: onSecondaryTapDown,
        overlayColor: m3eStateLayerOverlay(theme.colorScheme.onSurface),
        child: compactWidth != null
            ? SizedBox(width: compactWidth, child: cell)
            : cell,
      ),
    );
  }
}
