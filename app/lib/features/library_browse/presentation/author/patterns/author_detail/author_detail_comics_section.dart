import 'package:eromi/features/comic_metadata/public/ui/owner_chip_rows.dart';
import 'package:flutter/material.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:eromi/shared/ui/navigation/app_navigator_context.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:eromi/features/comic/public.dart';

const double kAuthorDetailComicCardWidth = 96;
const double kAuthorDetailComicCardHeight = 144;

/// 作者作品区：元数据 chip + 封面网格（无分区底色，贴合页面 canvas）。
class AuthorDetailComicsSection extends StatelessWidget {
  const AuthorDetailComicsSection({super.key, required this.detail});

  final AuthorDetail detail;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final M3ETypeScale type = theme.typeScale;
    final List<AuthorFacetCount> facets = <AuthorFacetCount>[
      ...detail.parodies,
      ...detail.characters,
      ...detail.tags,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.authorDetailComicsSection(detail.comicCount),
          style: type.titleSmall.copyWith(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.md),
        OwnerChipRows(
          kind: 'Author',
          ownerId: detail.id.toString(),
          fallback: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (facets.isNotEmpty) ...<Widget>[
                Wrap(
                  alignment: WrapAlignment.start,
                  spacing: kComicDetailMetaChipGap,
                  runSpacing: kComicDetailMetaChipGap,
                  children: <Widget>[
                    for (final AuthorFacetCount item in facets)
                      M3EChip(
                        label: '${item.name} ${item.attachmentCount}',
                        type: M3EChipType.suggestion,
                        onPressed: () {},
                      ),
                  ],
                ),
                SizedBox(height: theme.spacing.lg),
              ],
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.start,
          spacing: theme.spacing.sm,
          runSpacing: theme.spacing.sm,
          children: <Widget>[
            for (final AuthorTopComic comic in detail.topComics)
              _AuthorComicCoverCard(comic: comic),
          ],
        ),
      ],
    );
  }
}

class _AuthorComicCoverCard extends StatelessWidget {
  const _AuthorComicCoverCard({required this.comic});

  final AuthorTopComic comic;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = const BorderRadius.all(Radius.circular(12));
    return DesktopHoverLabel(
      message: comic.title,
      cursor: SystemMouseCursors.click,
      child: Semantics(
        button: true,
        label: comic.title,
        child: SizedBox(
          width: kAuthorDetailComicCardWidth,
          height: kAuthorDetailComicCardHeight,
          child: ClipRRect(
            borderRadius: radius,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => _handleTap(context),
                overlayColor: m3eStateLayerOverlay(
                  M3ETheme.of(context).colorScheme.onSurface,
                ),
                child: ComicCoverContent(comicId: comic.comicId),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _handleTap(BuildContext context) {
    appNavigatorOf(context).pushComicDetail(comic.comicId);
  }
}
