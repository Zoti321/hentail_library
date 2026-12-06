import 'package:flutter/material.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';

/// Secondary mutation chrome under the detail header.
///
/// ADR-0068 removed managed-layout takeover and root-archive notes.
/// Copy-in / delete-on-disk stay on the detail page when resource mutation is on.
class ImageSetDetailMutationSection extends StatelessWidget {
  const ImageSetDetailMutationSection({
    super.key,
    required this.libraryId,
    required this.imageSet,
  });

  final String libraryId;
  final ImageSet imageSet;

  @override
  Widget build(BuildContext context) {
    assert(imageSet.libraryId.isNotEmpty || libraryId.isNotEmpty);
    return const SizedBox.shrink();
  }
}
