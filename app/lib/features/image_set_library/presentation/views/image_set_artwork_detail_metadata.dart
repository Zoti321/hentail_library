import 'package:eromi/features/comic_metadata/public/ui/owner_chip_rows.dart';
import 'package:flutter/material.dart';
import 'package:eromi/features/image_set_library/domain/image_set_artwork.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/patterns/shared/detail_metadata_chip_rows.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Artwork 详情只读元数据：外链 + Tag / Parody / Character（无 Author，ADR-0079 §6）。
class ImageSetArtworkDetailMetadataReadonly extends StatelessWidget {
  const ImageSetArtworkDetailMetadataReadonly({
    super.key,
    required this.artwork,
    this.libraryId,
    required this.facets,
  });

  final ImageSetArtwork artwork;
  final String? libraryId;
  final ImageSetArtworkFacets facets;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final List<String> links = artwork.links;
    final bool hasFacets =
        facets.tags.isNotEmpty ||
        facets.parodies.isNotEmpty ||
        facets.characters.isNotEmpty;

    return Column(
      key: const Key('artworkDetailMetadataReadonly'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.artworkDetailLinksTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        if (links.isEmpty)
          Text(
            l10n.artworkDetailLinksEmpty,
            style: theme.typeScale.bodyMedium.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (int i = 0; i < links.length; i++)
            Padding(
              key: ValueKey<String>('artworkLinkRow-$i'),
              padding: EdgeInsets.only(bottom: theme.spacing.xs),
              child: Text(
                links[i],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.typeScale.bodyMedium.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
        OwnerChipRows(
          kind: 'Artwork',
          ownerId: artwork.artworkId,
          libraryId: libraryId,
          fallback: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasFacets) ...<Widget>[
                SizedBox(height: theme.spacing.lg),
                Text(
                  l10n.artworkDetailFacetsTitle,
                  style: theme.typeScale.titleMedium.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                SizedBox(height: theme.spacing.sm),
                DetailMetadataChipRows(
                  parodies: facets.parodies,
                  characters: facets.characters,
                  tags: facets.tags,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
