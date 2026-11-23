import 'package:flutter/material.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/author/patterns/author_detail/author_detail_comics_section.dart';
import 'package:hentai_library/features/library_browse/presentation/author/patterns/author_detail/author_detail_page_metrics.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_detail/author_detail_header.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// 作者详情正文：头部 + 作品区（无外层滚动，供 Lab 页或测试嵌入）。
class AuthorDetailBody extends ConsumerWidget {
  const AuthorDetailBody({super.key, required this.authorId});

  final int authorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<AuthorDetail?> asyncDetail = ref.watch(
      authorDetailProvider(authorId),
    );
    return asyncDetail.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (Object error, StackTrace stackTrace) => Text('$error'),
      data: (AuthorDetail? detail) {
        if (detail == null) {
          return Text(l10n.comicDetailNotFound);
        }
        final PageLayoutSpec layout = PageLayoutSpec.of(context);
        final M3EThemeData theme = M3ETheme.of(context);
        final double gap = theme.spacing.xxl;
        final bool hasComics = detail.comicCount > 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AuthorDetailHeader(
              detail: detail,
              contentMaxWidth: kAuthorDetailContentMaxWidth,
              horizontalInset: layout.horizontalInset,
              bannerTopInset: theme.spacing.xxl,
            ),
            if (hasComics) ...<Widget>[
              SizedBox(height: gap),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: layout.horizontalInset,
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: kAuthorDetailContentMaxWidth,
                    ),
                    child: AuthorDetailComicsSection(detail: detail),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
