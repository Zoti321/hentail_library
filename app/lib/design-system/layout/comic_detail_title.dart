import '../components/catalog/app_tooltip.dart';

import 'package:flutter/material.dart';

import 'page_layout_spec.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// 详情主标题（漫画 / 系列共用，最多两行，可选 tooltip）。
///
/// 字阶与页面标题同源：来自 [PageLayoutSpec.titleStyle]（基于 `headlineSmall`）。
class ComicDetailTitle extends StatelessWidget {
  const ComicDetailTitle({super.key, required this.title, this.maxLines = 2});

  final String title;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final TextStyle style = layout.titleStyle(
      theme.typeScale,
      theme.colorScheme.onSurface,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final TextPainter measure = TextPainter(
          text: TextSpan(text: title, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: maxLines,
        )..layout(maxWidth: constraints.maxWidth);
        final bool overflow = measure.didExceedMaxLines;
        measure.dispose();
        final Widget text = SelectableText(
          title,
          maxLines: maxLines,
          scrollBehavior: ScrollConfiguration.of(context)
              .copyWith(scrollbars: false, overscroll: false),
          style: style,
        );
        return overflow
            ? AppTooltip(
                message: title,
                keyboardFocus: false,
                excludeFromSemantics: true,
                child: text,
              )
            : text;
      },
    );
  }
}
