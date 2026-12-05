import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import 'image_set_artwork_detail_page_header.dart';
import 'image_set_artwork_detail_page_sliver.dart';

export 'image_set_artwork_move_target_list.dart';

/// Max cross-axis extent for Artwork page preview cells.
const double kArtworkPageThumbMaxExtent = 120;

/// Artwork 详情只读页面网格（无多选 / 拆分 / 移页）。
///
/// Builds a lazy [SliverGrid] so only viewport cells ensure preview thumbs.
class ImageSetArtworkDetailPageGrid extends StatelessWidget {
  const ImageSetArtworkDetailPageGrid({
    super.key,
    required this.l10n,
    required this.theme,
    required this.libraryId,
    required this.artwork,
    required this.imageById,
  });

  final AppLocalizations l10n;
  final M3EThemeData theme;
  final String libraryId;
  final ImageSetArtwork artwork;
  final Map<String, ImageSetImage> imageById;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: ImageSetArtworkDetailPageHeader(
            l10n: l10n,
            theme: theme,
            artwork: artwork,
          ),
        ),
        ImageSetArtworkDetailPageSliver(
          libraryId: libraryId,
          artwork: artwork,
          imageById: imageById,
          theme: theme,
        ),
      ],
    );
  }
}
