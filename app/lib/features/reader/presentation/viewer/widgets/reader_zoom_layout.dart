import 'package:flutter/material.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';

export 'reader_zoom_continuous_item.dart';

/// 将 [ReaderZoomMode] 映射为页图 `BoxFit`。
BoxFit readerZoomBoxFit(ReaderZoomMode mode) {
  return switch (mode) {
    ReaderZoomMode.fitScreen => BoxFit.contain,
    ReaderZoomMode.fitWidth => BoxFit.fitWidth,
    ReaderZoomMode.fitHeight => BoxFit.fitHeight,
    ReaderZoomMode.smartFill => BoxFit.cover,
    ReaderZoomMode.originalSize => BoxFit.none,
  };
}

/// 翻页页槽：按缩放模式包一层滚动 / 裁剪。
///
/// [child] 通常是 [ReaderPageTile]；本组件负责视口约束与溢出滚动。
class ReaderZoomPageSlot extends StatelessWidget {
  const ReaderZoomPageSlot({
    super.key,
    required this.mode,
    required this.child,
    this.aspectRatio,
  });

  final ReaderZoomMode mode;
  final Widget child;

  /// 已知宽高比时用于 `fitWidth` 预占位（条漫连续列表）；翻页可省略。
  final double? aspectRatio;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size viewport = Size(constraints.maxWidth, constraints.maxHeight);
        return switch (mode) {
          ReaderZoomMode.fitScreen || ReaderZoomMode.smartFill => SizedBox(
            width: viewport.width,
            height: viewport.height,
            child: child,
          ),
          ReaderZoomMode.fitWidth => _FitWidthSlot(
            viewport: viewport,
            aspectRatio: aspectRatio,
            child: child,
          ),
          ReaderZoomMode.fitHeight => _FitHeightSlot(
            viewport: viewport,
            aspectRatio: aspectRatio,
            child: child,
          ),
          ReaderZoomMode.originalSize => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: viewport.width,
                  minHeight: viewport.height,
                ),
                child: child,
              ),
            ),
          ),
        };
      },
    );
  }
}

class _FitWidthSlot extends StatelessWidget {
  const _FitWidthSlot({
    required this.viewport,
    required this.child,
    this.aspectRatio,
  });

  final Size viewport;
  final double? aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double? ratio = aspectRatio;
    if (ratio != null && ratio > 0) {
      final double height = viewport.width / ratio;
      final Widget sized = SizedBox(
        width: viewport.width,
        height: height,
        child: child,
      );
      if (height <= viewport.height) {
        return Center(child: sized);
      }
      return SingleChildScrollView(child: sized);
    }
    return SingleChildScrollView(
      child: SizedBox(width: viewport.width, child: child),
    );
  }
}

class _FitHeightSlot extends StatelessWidget {
  const _FitHeightSlot({
    required this.viewport,
    required this.child,
    this.aspectRatio,
  });

  final Size viewport;
  final double? aspectRatio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double? ratio = aspectRatio;
    if (ratio != null && ratio > 0) {
      final double width = viewport.height * ratio;
      final Widget sized = SizedBox(
        width: width,
        height: viewport.height,
        child: child,
      );
      if (width <= viewport.width) {
        return Center(child: sized);
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: sized,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(height: viewport.height, child: child),
    );
  }
}
