import 'chip_catalog.dart';

abstract interface class ChipCatalogRepository {
  Future<List<ChipCatalog>> listCatalogs();
  Future<List<MetadataChip>> listChips({int? catalogId});
  Future<List<MetadataChip>> queryChips({
    int? catalogId,
    MetadataChipSort sort = MetadataChipSort.name,
    bool unusedOnly = false,
  });
  Future<void> reorderCatalogs(List<int> catalogIds);
  Future<int?> resolveLegacy(String semantic, String name);
  Future<ChipCatalog> createCatalog(String name);
  Future<void> updateCatalog(ChipCatalog catalog);
  Future<List<Map<String, dynamic>>> previewCatalog(ChipCatalog catalog);
  Future<MetadataChip> createChip(
    int catalogId,
    String name, {
    String description = '',
    List<ChipAlias> aliases = const [],
  });
  Future<void> updateChip(
    int id,
    String name, {
    String description = '',
    List<ChipAlias> aliases = const [],
  });
  Future<Map<String, dynamic>> previewOperation(Map<String, dynamic> change);
  Future<Map<String, dynamic>> applyOperation(
    Map<String, dynamic> change, {
    required bool confirmed,
    List<Map<String, dynamic>> descriptions = const [],
    List<Map<String, dynamic>> singles = const [],
  });
  Future<void> setLock(String comicId, int catalogId, bool locked);
  Future<ComicChipSelection> readSelection(
    String libraryId,
    List<String> comicIds,
  );
  Future<ComicChipPreview> previewDrafts(
    String libraryId,
    ComicChipSelection baseline,
    List<ComicChipDraft> drafts,
  );
  Future<ComicChipPreview> applyDrafts(
    String libraryId,
    ComicChipSelection baseline,
    List<ComicChipDraft> drafts, {
    required bool confirmed,
  });
}
