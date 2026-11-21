import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_page_metrics.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_view_object.dart';
import 'package:hentai_library/features/series/presentation/patterns/series_detail/series_detail_comics_grid.dart';

/// 系列漫画列表区：网格 + 底部分页。
class SeriesDetailComicsSection extends StatelessWidget {
  const SeriesDetailComicsSection({
    super.key,
    this.gridSectionKey,
    required this.seriesId,
    required this.pageItems,
    required this.page,
    required this.pageSize,
    required this.totalPages,
    required this.onPageChanged,
    this.onComicTap,
    this.paginationEnabled = true,
  });

  final Key? gridSectionKey;
  final String seriesId;
  final List<SeriesDetailComicItem> pageItems;
  final int page;
  final int pageSize;
  final int totalPages;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int>? onComicTap;
  final bool paginationEnabled;

  @override
  Widget build(BuildContext context) {
    final WindowSizeClass sizeClass = windowSizeClassOf(context);
    final double paginationGap =
        SeriesDetailPageMetrics.paginationVerticalSpacing(sizeClass);

    return SliverMainAxisGroup(
      slivers: <Widget>[
        SliverToBoxAdapter(key: gridSectionKey, child: const SizedBox.shrink()),
        SeriesDetailComicsGrid(
          seriesId: seriesId,
          page: page,
          pageSize: pageSize,
          items: pageItems,
          onComicTap: onComicTap,
        ),
        if (paginationEnabled)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: paginationGap),
              child: Align(
                alignment: Alignment.centerRight,
                child: Pagination(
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
