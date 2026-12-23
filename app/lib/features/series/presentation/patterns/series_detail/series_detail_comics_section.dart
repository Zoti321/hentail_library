import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_page_metrics.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_comics_grid.dart';

/// 系列漫画列表区：网格 + 底部分页。
class SeriesDetailComicsSection extends StatelessWidget {
  const SeriesDetailComicsSection({
    super.key,
    this.gridSectionKey,
    required this.grid,
    required this.page,
    required this.totalPages,
    required this.onPageChanged,
    this.paginationEnabled = true,
  });

  final Key? gridSectionKey;
  final SeriesDetailComicsGrid grid;
  final int page;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  final bool paginationEnabled;

  @override
  Widget build(BuildContext context) {
    final WindowSizeClass sizeClass = windowSizeClassOf(context);
    final double paginationGap =
        SeriesDetailPageMetrics.paginationVerticalSpacing(sizeClass);

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(key: gridSectionKey, child: const SizedBox.shrink()),
        grid,
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: paginationGap),
            child: Align(
              alignment: Alignment.centerRight,
              child: Pagination(
                enabled: paginationEnabled,
                page: page,
                totalPages: totalPages,
                onPageChanged: onPageChanged,
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: SeriesDetailPageMetrics.scrollBottomInset),
        ),
      ],
    );
  }
}
