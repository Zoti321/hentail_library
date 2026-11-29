import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/application/manage_trashed_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_image.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_trash_section.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:riverpod/misc.dart' show Override;

import '../preview/md3e_image_set_browse_preview_data.dart';

/// Lab / Widgetbook：图集详情「回收站」区域（展开态，列表与禁用彻底删除状态）。无 FRB；写入为空操作。
class ImageSetTrashSectionLabHost extends StatelessWidget {
  const ImageSetTrashSectionLabHost({
    super.key,
    this.entries = _mixedEntries,
    this.canPurge = false,
  });

  static const List<TrashedArtworkEntry> _mixedEntries = <TrashedArtworkEntry>[
    TrashedArtworkEntry(
      artworkId: 'lab-trashed',
      title: 'Trashed whole artwork',
      artworkTrashed: true,
      trashedPageImageIds: <String>['a1', 'a2'],
    ),
    TrashedArtworkEntry(
      artworkId: 'lab-partial',
      title: 'Artwork with a trashed page',
      artworkTrashed: false,
      trashedPageImageIds: <String>['a2'],
    ),
  ];

  final List<TrashedArtworkEntry> entries;
  final bool canPurge;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: _overrides(entries: entries),
      child: Scaffold(
        body: Padding(
          padding: EdgeInsets.all(16),
          child: ImageSetTrashSection(
            libraryId: 'lab-library',
            imageSetId: Md3eImageSetBrowsePreviewData.alpha.imageSetId,
            canPurge: canPurge,
            initiallyExpanded: true,
          ),
        ),
      ),
    );
  }
}

List<Override> _overrides({
  required List<TrashedArtworkEntry> entries,
}) => <Override>[
  libraryRevisionStateProvider.overrideWithValue(const LibraryRevisionState()),
  imageSetTrashedArtworkEntriesProvider.overrideWith(
    (Ref ref, ImageSetArtworkScope scope) async => entries,
  ),
  imageSetImagesQueryProvider.overrideWithValue(
    (String libraryId, String imageSetId) async =>
        Md3eImageSetBrowsePreviewData.alphaImages,
  ),
  imageSetPageBytesQueryProvider.overrideWithValue(
    (String libraryId, ImageSetImage image) async =>
        Md3eImageSetBrowsePreviewData.png1x1,
  ),
  imageSetManageTrashedArtworksProvider.overrideWith(
    (Ref ref) => ManageTrashedImageSetArtworksUseCase(
      const _LabNoopArtworkPort(),
      _LabNoopEvents(),
    ),
  ),
];

class _LabNoopArtworkPort implements ImageSetArtworkPort {
  const _LabNoopArtworkPort();

  @override
  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _LabNoopEvents implements DomainEventPublisher {
  @override
  void publish(DomainEvent event) {}
}
