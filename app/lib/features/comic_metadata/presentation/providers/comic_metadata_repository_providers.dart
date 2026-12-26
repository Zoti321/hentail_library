import 'package:eromi/features/comic_metadata/domain/catalog_repository.dart';
import 'package:eromi/features/comic_metadata/domain/named_facet_form_listing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_metadata/domain/author_repository.dart';
import 'package:eromi/features/comic_metadata/domain/named_facet_dictionary_repository.dart';
import 'package:eromi/features/comic_metadata/domain/named_facet_management_repository.dart';
import 'package:eromi/features/comic_metadata/domain/tag_repository.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog_repository.dart';
import 'package:eromi/shared/presentation/providers/required_provider.dart';

/// comic_metadata owner 的 Repository token（#515；实现由 bootstrap 注入）。

final Provider<CatalogRepository> catalogRepoProvider = requiredProvider(
  'catalogRepoProvider',
);

final Provider<TagRepository> tagRepoProvider = requiredProvider(
  'tagRepoProvider',
);

final Provider<ChipCatalogRepository> chipCatalogRepoProvider =
    requiredProvider('chipCatalogRepoProvider');

final Provider<AuthorRepository> authorRepoProvider = requiredProvider(
  'authorRepoProvider',
);

final Provider<NamedFacetManagementRepository>
namedFacetManagementRepoProvider = requiredProvider(
  'namedFacetManagementRepoProvider',
);

final Provider<NamedFacetDictionaryRepository> parodyRepoProvider =
    requiredProvider('parodyRepoProvider');

final Provider<NamedFacetDictionaryRepository> characterRepoProvider =
    requiredProvider('characterRepoProvider');

final Provider<NamedFacetFormListing> namedFacetFormListingProvider =
    requiredProvider('namedFacetFormListingProvider');

typedef ApplyChipBrowseFilter = Future<void> Function({
  required String libraryId,
  required int catalogId,
  required int chipId,
  required bool imageSet,
});
final Provider<ApplyChipBrowseFilter> applyChipBrowseFilterProvider =
    requiredProvider('applyChipBrowseFilterProvider');

final chipRevisionProvider = Provider<int>((ref) => 0);
