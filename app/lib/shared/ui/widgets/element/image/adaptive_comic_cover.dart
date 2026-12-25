import 'package:flutter/material.dart';
import 'package:eromi/shared/ui/models/comic_cover_source.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/shared/ui/widgets/element/image/app_comic_image.dart';
import 'package:eromi/shared/ui/widgets/element/image/cover_image_copy_menu.dart';

/// Adaptive comic cover with a fixed container aspect ratio and soft letterbox.
class AdaptiveComicCover extends StatefulWidget {
  const AdaptiveComicCover({
    super.key,
    required this.coverDisplay,
    required this.containerAspectRatio,
    this.filterQuality = FilterQuality.medium,
    this.placeholder = const SizedBox.expand(),
    this.errorPlaceholder,
    this.backgroundColor,
    this.clipBorderRadius,
    this.showShadow = false,
    this.gaplessPlayback = true,
    this.onDecodeError,
    this.enableImageCopy = false,
  });

  final ComicCoverSource? coverDisplay;
  final double containerAspectRatio;
  final FilterQuality filterQuality;
  final Widget placeholder;
  final Widget? errorPlaceholder;
  final Color? backgroundColor;
  final BorderRadius? clipBorderRadius;
  final bool showShadow;

  /// 详情 / Hero 场景默认 true，避免交接闪烁。
  final bool gaplessPlayback;
  final VoidCallback? onDecodeError;
  final bool enableImageCopy;

  @override
  State<AdaptiveComicCover> createState() => _AdaptiveComicCoverState();
}

class _AdaptiveComicCoverState extends State<AdaptiveComicCover> {
  Size? _imageSize;

  @override
  void didUpdateWidget(covariant AdaptiveComicCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ComicCoverSource? oldCover = oldWidget.coverDisplay;
    final ComicCoverSource? nextCover = widget.coverDisplay;
    if (!(oldCover?.hasSameImageAs(nextCover) ?? nextCover == null)) {
      _imageSize = null;
    }
  }

  Color _resolveBackgroundColor(BuildContext context) {
    return widget.backgroundColor ?? coverLetterboxColor(context);
  }

  void _onImageSize(Size size, ComicCoverSource? source) {
    if (!mounted ||
        !(source?.hasSameImageAs(widget.coverDisplay) ??
            widget.coverDisplay == null) ||
        _imageSize == size) {
      return;
    }
    // Header peek already drove the same fit — record size without rebuild.
    final Size? peeked = peekCoverImageSize(widget.coverDisplay?.memoryBytes);
    if (_imageSize == null && peeked == size && !widget.enableImageCopy) {
      _imageSize = size;
      return;
    }
    setState(() => _imageSize = size);
  }

  ValueChanged<Size> _imageSizeReporter(ComicCoverSource? source) =>
      (size) => _onImageSize(size, source);

  BoxFit get _resolvedFit {
    final Size? known =
        _imageSize ?? peekCoverImageSize(widget.coverDisplay?.memoryBytes);
    return coverFitForImageSize(
      imageSize: known,
      boxAspect: widget.containerAspectRatio,
    );
  }

  @override
  Widget build(BuildContext context) {
    final BorderRadius? borderRadius = widget.clipBorderRadius;
    final ComicCoverSource? source = widget.coverDisplay;
    Widget result = AspectRatio(
      aspectRatio: widget.containerAspectRatio,
      child: ColoredBox(
        color: _resolveBackgroundColor(context),
        child: AppComicImage(
          memoryBytes: widget.coverDisplay?.memoryBytes,
          filePath: widget.coverDisplay?.filePath,
          fit: _resolvedFit,
          filterQuality: widget.filterQuality,
          gaplessPlayback: widget.gaplessPlayback,
          placeholder: widget.placeholder,
          errorPlaceholder: widget.errorPlaceholder ?? widget.placeholder,
          onDecodeError: widget.onDecodeError,
          onImageSize: _imageSizeReporter(source),
        ),
      ),
    );
    if (borderRadius != null) {
      result = ClipRRect(borderRadius: borderRadius, child: result);
    }
    if (widget.enableImageCopy) {
      result = CoverImageCopyMenu(
        source: _imageSize == null ? null : widget.coverDisplay,
        child: result,
      );
    }
    if (!widget.showShadow) {
      return result;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: context.shadows.catalogCardRest,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: result,
    );
  }
}
