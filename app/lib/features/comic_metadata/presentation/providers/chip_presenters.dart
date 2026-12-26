import 'dart:typed_data';

import 'package:eromi/features/comic_metadata/domain/catalog_repository.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/comic_metadata_repository_providers.dart';
import 'package:eromi/shared/domain/library/library_age_restriction_filter.dart';
import 'package:eromi/shared/presentation/providers/catalog_state_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef OwnerChipData = ({
  List<ChipCatalog> catalogs,
  List<MetadataChip> chips,
  Map<int, int> counts,
});

final ownerChipsProvider = FutureProvider.autoDispose
    .family<OwnerChipData, ({String kind, String id})>((ref, key) async {
      final repo = ref.watch(chipCatalogRepoProvider);
      final showR18 =
          key.kind == 'Artwork' ||
          key.kind == 'ImageSet' ||
          ref.watch(libraryComicAgeRestrictionStateProvider) !=
              LibraryAgeRestrictionFilter.allAges;
      final ((catalogs, chips), counts) = await (
        ref.watch(chipDictionaryProvider.future),
        repo.ownerChips(key.kind, key.id, showR18: showR18),
      ).wait;
      return (catalogs: catalogs, chips: chips, counts: counts);
    }, retry: (_, _) => null);

final chipDictionaryProvider = FutureProvider.autoDispose((ref) {
  ref.watch(chipRevisionProvider);
  final repo = ref.watch(chipCatalogRepoProvider);
  return (repo.listCatalogs(), repo.listChips()).wait;
});

final chipManagementActionsProvider = Provider((ref) {
  final repository = ref.watch(chipCatalogRepoProvider);
  return (
    load: () => (repository.listCatalogs(), repository.listChips()).wait,
    createCatalog: repository.createCatalog,
    previewCatalog: repository.previewCatalog,
    updateCatalog: repository.updateCatalog,
    reorderCatalogs: repository.reorderCatalogs,
    previewOperation: repository.previewOperation,
    applyOperation: repository.applyOperation,
    createChip: repository.createChip,
    updateChip: repository.updateChip,
    chipResources: repository.chipResources,
  );
});

final chipExchangeProvider = Provider((ref) {
  final repository = ref.watch(chipCatalogRepoProvider);
  return (
    importDictionary: repository.importDictionary,
    exportDictionary: repository.exportDictionary,
  );
});

final chipSourceSettingsProvider = Provider((ref) {
  final repository = ref.watch(chipCatalogRepoProvider);
  return (
    load: () => (repository.listCatalogs(), repository.sourceRules()).wait,
    save: repository.configureSource,
  );
});

final chipLibraryProvider = Provider(
  (ref) => ref.watch(chipCatalogRepoProvider).selectionLibraryId,
);

final loadCatalogEditorProvider = Provider((ref) {
  final repository = ref.watch(catalogRepoProvider);
  return (CatalogTarget target) async {
    final profile = await repository.read(target);
    final cover = profile['has_cover'] == true
        ? await repository.cover(target)
        : null;
    Future<void> save(CatalogData patch, Uint8List? replacement) => repository
        .save(target, profile['version']! as String, patch, replacement);
    return (profile, cover, save);
  };
});

final artworkChipActionsProvider = Provider((ref) {
  final repository = ref.watch(chipCatalogRepoProvider);
  return (create: repository.createChip, save: repository.updateArtwork);
});
