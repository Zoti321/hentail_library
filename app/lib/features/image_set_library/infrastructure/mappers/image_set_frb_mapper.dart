import 'package:eromi/infrastructure/frb/chip_browse_frb.dart';

import 'dart:typed_data';

import 'package:eromi/features/image_set_library/domain/image_set.dart';
import 'package:eromi/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:eromi/features/image_set_library/domain/image_set_facets.dart';
import 'package:eromi/features/image_set_library/domain/image_set_facets_patch.dart';
import 'package:eromi/features/image_set_library/domain/image_set_image.dart';
import 'package:eromi/features/image_set_library/domain/image_set_image_thumb_event.dart';
import 'package:eromi/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:eromi/src/rust/api/image_set.dart' as rust;

rust.ImageSetFacetFilterDto imageSetFacetFilterToFrb(
  ImageSetFacetFilter filter,
) => rust.ImageSetFacetFilterDto(
  any: filter.any.toList()..sort(),
  unassigned: filter.unassigned,
);

rust.ImageSetSortOptionDto imageSetSortToFrb(ImageSetSortOption sort) =>
    rust.ImageSetSortOptionDto(
      field: switch (sort.field) {
        ImageSetSortField.name => rust.ImageSetSortFieldDto.name,
        ImageSetSortField.imageCount => rust.ImageSetSortFieldDto.imageCount,
        ImageSetSortField.createdAt => rust.ImageSetSortFieldDto.createdAt,
        ImageSetSortField.relativePath =>
          rust.ImageSetSortFieldDto.relativePath,
      },
      descending: sort.descending,
    );

rust.ImageSetGroupingDto imageSetGroupingToFrb(ImageSetGrouping grouping) =>
    switch (grouping) {
      ImageSetGrouping.none => rust.ImageSetGroupingDto.none,
      ImageSetGrouping.byAuthor => rust.ImageSetGroupingDto.byAuthor,
    };

rust.ImageSetFilterDto imageSetFilterToFrb({
  required String libraryId,
  required ImageSetBrowsePreferences preferences,
}) => rust.ImageSetFilterDto(
  chips: mapChipBrowse(preferences.chips),
  libraryId: libraryId,
  authors: imageSetFacetFilterToFrb(preferences.authors),
  tags: imageSetFacetFilterToFrb(preferences.tags),
  parodies: imageSetFacetFilterToFrb(preferences.parodies),
  characters: imageSetFacetFilterToFrb(preferences.characters),
  requireImages: preferences.requireImages,
);

ImageSetCatalogItem imageSetCatalogItemFromFrb(
  rust.ImageSetCatalogItemDto dto,
) => ImageSetCatalogItem(
  imageSet: imageSetFromFrb(dto.imageSet),
  imageCount: dto.imageCount.toInt(),
  createdAt: dto.createdAt.toInt(),
  groupAuthorName: dto.groupAuthor?.name,
  groupChipName: dto.groupChipName,
);

PagedImageSetCatalog pagedImageSetCatalogFromFrb(
  rust.PagedImageSetCatalogDto dto,
) => PagedImageSetCatalog(
  items: dto.items.map(imageSetCatalogItemFromFrb).toList(),
  totalCount: dto.totalCount.toInt(),
  page: dto.page,
  pageSize: dto.pageSize,
);

ImageSet imageSetFromFrb(rust.ImageSetDto dto) => ImageSet(
  imageSetId: dto.imageSetId,
  libraryId: dto.libraryId,
  relativePath: dto.relativePath,
  name: dto.name,
  isRoot: dto.isRoot,
  nameLocked: dto.nameLocked,
);

ImageSetFacets imageSetFacetsFromFrb(rust.ImageSetFacetsDto dto) =>
    ImageSetFacets(
      authors: List<String>.of(dto.authors),
      tags: List<String>.of(dto.tags),
      parodies: List<String>.of(dto.parodies),
      characters: List<String>.of(dto.characters),
    );

rust.UpdateImageSetFacetsDto imageSetFacetsPatchToFrb(
  ImageSetFacetsPatch patch,
) => rust.UpdateImageSetFacetsDto(authors: patch.authors);

ImageSetImage imageSetImageFromFrb(rust.ImageSetImageDto dto) => ImageSetImage(
  imageSetImageId: dto.imageSetImageId,
  imageSetId: dto.imageSetId,
  libraryId: dto.libraryId,
  carrierRelativePath: dto.carrierRelativePath,
  memberPath: dto.memberPath,
  carrierKind: dto.carrierKind,
  name: dto.name,
  width: dto.width,
  height: dto.height,
);

rust.ImageSetImageDto imageSetImageToFrb(ImageSetImage image) =>
    rust.ImageSetImageDto(
      imageSetImageId: image.imageSetImageId,
      imageSetId: image.imageSetId,
      libraryId: image.libraryId,
      carrierRelativePath: image.carrierRelativePath,
      memberPath: image.memberPath,
      carrierKind: image.carrierKind,
      name: image.name,
      width: image.width,
      height: image.height,
    );

ImageSetLibraryGates imageSetLibraryGatesFromFrb(
  rust.ImageSetLibraryGatesDto dto,
) => ImageSetLibraryGates(resourceMutation: dto.resourceMutation);

ImageSetImageThumbEvent imageSetImageThumbEventFromFrb(
  rust.ImageSetImageThumbEventDto event,
) => switch (event) {
  rust.ImageSetImageThumbEventDto_Ready(
    :final String imageSetImageId,
    :final Uint8List? thumbnail,
  ) =>
    ImageSetImageThumbReady(
      imageSetImageId: imageSetImageId,
      thumbnail: thumbnail,
    ),
};
