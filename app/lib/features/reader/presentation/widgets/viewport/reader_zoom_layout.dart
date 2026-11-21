import 'package:flutter/material.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';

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
/// [child] 通常是 [ReaderImageItem]；本组件负责视口约束与溢出滚动。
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
        final Size viewport = Size(
          constraints.maxWidth,
          constraints.maxHeight,
        );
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
      child: SizedBox(
        width: viewport.width,
        child: child,
      ),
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
      child: SizedBox(
        height: viewport.height,
        child: child,
      ),
    );
  }
}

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
      ReaderZoomMode.fitScreen => _continuousFitScreen(
        safeAspect,
      ),
      ReaderZoomMode.fitWidth => AspectRatio(
        aspectRatio: safeAspect,
        child: child,
      ),
      ReaderZoomMode.fitHeight => _continuousFitHeight(safeAspect),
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

  /// 整页落入视口：竖长页贴宽；横宽页缩到高度不超出视口。
  Widget _continuousFitScreen(double safeAspect) {
    final double widthIfFitWidth = viewportWidth;
    final double heightIfFitWidth = widthIfFitWidth / safeAspect;
    if (heightIfFitWidth <= viewportHeight) {
      return AspectRatio(aspectRatio: safeAspect, child: child);
    }
    final double width = viewportHeight * safeAspect;
    return Center(
      child: SizedBox(
        width: width,
        height: viewportHeight,
        child: child,
      ),
    );
  }

  Widget _continuousFitHeight(double safeAspect) {
    final double width = viewportHeight * safeAspect;
    final Widget sized = SizedBox(
      width: width,
      height: viewportHeight,
      child: child,
    );
    if (width <= viewportWidth) {
      return Center(child: sized);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: sized,
    );
  }
}
