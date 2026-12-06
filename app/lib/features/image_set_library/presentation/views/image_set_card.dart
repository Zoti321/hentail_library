import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_cover.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// Image-set catalog card: same [ComicCard] anatomy as comic / series grids.
class ImageSetCard extends StatelessWidget {
  const ImageSetCard({
    super.key,
    required this.libraryId,
    required this.imageSetId,
    required this.title,
    required this.imageCount,
    required this.onTap,
  });

  final String libraryId;
  final String imageSetId;
  final String title;
  final int imageCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final String countLabel = l10n.imageSetDetailImageCount(imageCount);

    return ComicCard(
      title: title,
      subtitle: countLabel,
      cover: ImageSetCover(libraryId: libraryId, imageSetId: imageSetId),
      onTap: onTap,
    );
  }
}
