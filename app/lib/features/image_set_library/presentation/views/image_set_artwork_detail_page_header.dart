import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Heading shown above an artwork's page previews.
class ImageSetArtworkDetailPageHeader extends StatelessWidget {
  const ImageSetArtworkDetailPageHeader({
    super.key,
    required this.l10n,
    required this.theme,
    required this.artwork,
  });

  final AppLocalizations l10n;
  final M3EThemeData theme;
  final ImageSetArtwork artwork;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${l10n.artworkDetailPagesTitle} · '
          '${l10n.artworkPageCount(artwork.pageImageIds.length)}',
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
      ],
    );
  }
}
