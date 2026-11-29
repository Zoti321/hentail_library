import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_artwork_detail_page.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/ui/catalog/detail/detail_not_found_status.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// go_router Artwork 详情落地页：按 [imageSetId] 解析 Image set 后渲染 [ImageSetArtworkDetailPage]。
class ImageSetArtworkDetailRoutePage extends ConsumerWidget {
  const ImageSetArtworkDetailRoutePage({
    super.key,
    required this.libraryId,
    required this.imageSetId,
    required this.artworkId,
  });

  final String libraryId;
  final String imageSetId;
  final String artworkId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ImageSet?> imageSetAsync = ref.watch(
      imageSetForRouteProvider((libraryId: libraryId, imageSetId: imageSetId)),
    );
    return imageSetAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (Object error, StackTrace _) =>
          Scaffold(body: Center(child: Text(appErrorMessage(error)))),
      data: (ImageSet? imageSet) => imageSet == null
          ? DetailNotFoundStatus(
              key: ValueKey<String>(artworkId),
              icon: LucideIcons.images,
              label: context.l10n.artworkDetailNotFound,
            )
          : ImageSetArtworkDetailPage(
              libraryId: libraryId,
              imageSet: imageSet,
              artworkId: artworkId,
            ),
    );
  }
}
