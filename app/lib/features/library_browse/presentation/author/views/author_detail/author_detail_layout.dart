import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hentai_library/features/library_browse/presentation/author/actions/author_edit_presenters.dart';
import 'package:hentai_library/features/library_browse/presentation/author/patterns/author_detail/author_detail_comics_section.dart';
import 'package:hentai_library/features/library_browse/presentation/author/patterns/author_detail/author_detail_page_header.dart';
import 'package:hentai_library/features/library_browse/presentation/author/patterns/author_detail/author_detail_page_metrics.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_header.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 作者资料 Lab：顶栏随滚动 + 全宽横幅与左对齐作品区。
class AuthorDetailLayout extends StatefulWidget {
  const AuthorDetailLayout({
    super.key,
    required this.detail,
    this.onBack,
    this.scrollController,
  });

  final AuthorDetail detail;
  final VoidCallback? onBack;
  final ScrollController? scrollController;

  @override
  State<AuthorDetailLayout> createState() => _AuthorDetailPageState();
}

class _AuthorDetailPageState extends State<AuthorDetailLayout> {
  late final ScrollController _scrollController;
  late final bool _ownsScrollController;

  @override
  void initState() {
    super.initState();
    _ownsScrollController = widget.scrollController == null;
    _scrollController = widget.scrollController ?? ScrollController();
  }

  @override
  void dispose() {
    if (_ownsScrollController) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final M3EColorScheme scheme = M3ETheme.of(context).colorScheme;
    final PageLayoutSpec layout = PageLayoutSpec.of(context);
    final double horizontalPadding = layout.horizontalInset;
    final M3EThemeData theme = M3ETheme.of(context);
    final double contentGap = theme.spacing.xxl;
    final bool hasComics = widget.detail.comicCount > 0;

    final Widget header = AuthorDetailPageHeader(
      onBack: widget.onBack,
      onEdit: () => unawaited(
        showAuthorEditDialog(context: context, detail: widget.detail),
      ),
    );

    return ColoredBox(
      color: labBrowseCanvasColor(scheme),
      child: Stack(
        children: <Widget>[
          CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: PageHeaderChrome(layout: layout, child: header),
              ),
              SliverToBoxAdapter(
                child: AuthorDetailHeader(
                  detail: widget.detail,
                  contentMaxWidth: kAuthorDetailContentMaxWidth,
                  horizontalInset: horizontalPadding,
                  bannerTopInset: theme.spacing.xxl,
                ),
              ),
              if (hasComics)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    contentGap,
                    horizontalPadding,
                    layout.bodyBottomInset,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: kAuthorDetailContentMaxWidth,
                        ),
                        child: AuthorDetailComicsSection(
                          detail: widget.detail,
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: SizedBox(height: layout.bodyBottomInset),
                ),
            ],
          ),
          ExpressiveLibraryScrollToTopButton(
            scrollController: _scrollController,
            horizontalPadding: horizontalPadding,
          ),
        ],
      ),
    );
  }
}
