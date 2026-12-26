import 'chip_catalog.dart';
import 'chip_browse.dart';

abstract interface class ChipCatalogRepository {
  Future<List<Map<String, dynamic>>> sourceRules();
  Future<void> configureSource(Map<String, dynamic> rule);
  Future<Map<String, dynamic>> previewSource(Map<String, dynamic> proposal);
  Future<void> applySource(
    String operationId,
    Map<String, dynamic> plan, {
    required bool approved,
    required bool reviewedRemovals,
  });
  Future<void> undoSource(String operationId);
  Future<Map<int, int>> ownerChips(
    String kind,
    String id, {
    required bool showR18,
  });
  Future<void> updateArtwork(
    String libraryId,
    String artworkId,
    Map<int, List<int>> catalogs,
  );
  Future<ChipRedirects> browseRedirects();
  Future<String> exportDictionary();
  Future<void> importDictionary(String json, int? catalogId);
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
  Future<void> updateCatalog(
    ChipCatalog catalog, {
    List<Map<String, dynamic>> singles = const [],
  });
  Future<List<ChipResource>> chipResources(int chipId, {required bool showR18});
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
  Future<String> selectionLibraryId(String comicId);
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
