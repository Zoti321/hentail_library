import 'package:flutter/material.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';

/// 条漫连续列表单项：按缩放模式决定高度占位与横向滚动。
class ReaderZoomContinuousItem extends StatelessWidget {
  const ReaderZoomContinuousItem({
    super.key,
    required this.mode,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.aspectRatio,
    required this.child,
  });

  final ReaderZoomMode mode;
  final double viewportWidth;
  final double viewportHeight;
  final double aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double safeAspect = aspectRatio > 0 ? aspectRatio : 0.7;
    return switch (mode) {
      ReaderZoomMode.fitScreen => _ContinuousFitScreen(
        aspectRatio: safeAspect,
        viewportWidth: viewportWidth,
        viewportHeight: viewportHeight,
        child: child,
      ),
      ReaderZoomMode.fitWidth => AspectRatio(
        aspectRatio: safeAspect,
        child: child,
      ),
      ReaderZoomMode.fitHeight => _ContinuousFitHeight(
        aspectRatio: safeAspect,
        viewportWidth: viewportWidth,
        viewportHeight: viewportHeight,
        child: child,
      ),
      ReaderZoomMode.smartFill => AspectRatio(
        aspectRatio: safeAspect,
        child: child,
      ),
      ReaderZoomMode.originalSize => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: viewportWidth),
          child: child,
        ),
      ),
    };
  }
}

/// Fits tall pages to width and wide pages to height without overflow.
class _ContinuousFitScreen extends StatelessWidget {
  const _ContinuousFitScreen({
    required this.aspectRatio,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.child,
  });

  final double aspectRatio;
  final double viewportWidth;
  final double viewportHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double heightIfFitWidth = viewportWidth / aspectRatio;
    if (heightIfFitWidth <= viewportHeight) {
      return AspectRatio(aspectRatio: aspectRatio, child: child);
    }
    final double width = viewportHeight * aspectRatio;
    return Center(
      child: SizedBox(width: width, height: viewportHeight, child: child),
    );
  }
}

class _ContinuousFitHeight extends StatelessWidget {
  const _ContinuousFitHeight({
    required this.aspectRatio,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.child,
  });

  final double aspectRatio;
  final double viewportWidth;
  final double viewportHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double width = viewportHeight * aspectRatio;
    final Widget sized = SizedBox(
      width: width,
      height: viewportHeight,
      child: child,
    );
    if (width <= viewportWidth) return Center(child: sized);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: sized,
    );
  }
}
