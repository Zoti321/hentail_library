import 'dart:convert';

import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog_repository.dart';
import 'package:eromi/src/rust/api/chip_catalog.dart' as frb;

typedef ChipCatalogTransport = Future<String> Function(String request);

class ChipCatalogRepositoryImpl implements ChipCatalogRepository {
  ChipCatalogRepositoryImpl({ChipCatalogTransport? transport})
    : _transport =
          transport ??
          ((request) => frb.chipCatalogRequestFrb(requestJson: request));
  final ChipCatalogTransport _transport;
  Future<dynamic> _request(
    String operation, [
    Map<String, dynamic> fields = const {},
  ]) async {
    final result = jsonDecode(
      await _transport(
        jsonEncode({
          'version': 1,
          'request': {'operation': operation, ...fields},
        }),
      ),
    ) as Map<String, dynamic>;
    if (result['version'] != 1) {
      throw const FormatException('Unsupported chip contract version');
    }
    return result['result'];
  }

  @override
  Future<List<ChipCatalog>> listCatalogs() async =>
      (await _request('ListCatalogs') as List<dynamic>)
          .map((v) => ChipCatalog.fromJson(v as Map<String, dynamic>))
          .toList(growable: false);
  @override
  Future<List<MetadataChip>> listChips({int? catalogId}) async =>
      (await _request('ListChips', {'catalog_id': catalogId}) as List<dynamic>)
          .map((v) => MetadataChip.fromJson(v as Map<String, dynamic>))
          .toList(growable: false);

  @override
  Future<List<MetadataChip>> queryChips({
    int? catalogId,
    MetadataChipSort sort = MetadataChipSort.name,
    bool unusedOnly = false,
  }) async =>
      (await _request('QueryChips', {
            'catalog_id': catalogId,
            'sort': sort == MetadataChipSort.name ? 'Name' : 'Usage',
            'unused_only': unusedOnly,
          }) as List<dynamic>)
          .map((value) => MetadataChip.fromJson(value as Map<String, dynamic>))
          .toList(growable: false);

  @override
  Future<void> reorderCatalogs(List<int> catalogIds) async {
    await _request('ReorderCatalogs', {'catalog_ids': catalogIds});
  }

  @override
  Future<int?> resolveLegacy(String semantic, String name) async =>
      await _request('ResolveLegacy', {'semantic': semantic, 'name': name})
          as int?;
  @override
  Future<ChipCatalog> createCatalog(String name) async => ChipCatalog.fromJson(
    await _request('CreateCatalog', {'name': name}) as Map<String, dynamic>,
  );
  @override
  Future<void> updateCatalog(ChipCatalog catalog) async {
    await _request('UpdateCatalog', {'catalog': catalog.toJson()});
  }

  @override
  Future<List<Map<String, dynamic>>> previewCatalog(
    ChipCatalog catalog,
  ) async =>
      (await _request('PreviewCatalog', {'catalog': catalog.toJson()})
              as List<dynamic>)
          .map((value) => value as Map<String, dynamic>)
          .toList(growable: false);

  @override
  Future<MetadataChip> createChip(
    int catalogId,
    String name, {
    String description = '',
    List<ChipAlias> aliases = const [],
  }) async => MetadataChip.fromJson(
    await _request('CreateChip', {
      'catalog_id': catalogId,
      'name': name,
      'description': description,
      'aliases': aliases.map((a) => a.toJson()).toList(),
    }) as Map<String, dynamic>,
  );
  @override
  Future<void> updateChip(
    int id,
    String name, {
    String description = '',
    List<ChipAlias> aliases = const [],
  }) async {
    await _request('UpdateChip', {
      'id': id,
      'name': name,
      'description': description,
      'aliases': aliases.map((a) => a.toJson()).toList(),
    });
  }

  @override
  Future<Map<String, dynamic>> previewOperation(
    Map<String, dynamic> change,
  ) async =>
      await _request('PreviewOperation', {'change': change})
          as Map<String, dynamic>;
  @override
  Future<Map<String, dynamic>> applyOperation(
    Map<String, dynamic> change, {
    required bool confirmed,
    List<Map<String, dynamic>> descriptions = const [],
    List<Map<String, dynamic>> singles = const [],
  }) async => await _request('ApplyOperation', {
    'change': change,
    'confirmed': confirmed,
    'descriptions': descriptions,
    'singles': singles,
  }) as Map<String, dynamic>;
  @override
  Future<void> setLock(String comicId, int catalogId, bool locked) async {
    await _request('SetLock', {
      'comic_id': comicId,
      'catalog_id': catalogId,
      'locked': locked,
    });
  }

  @override
  Future<ComicChipSelection> readSelection(
    String libraryId,
    List<String> comicIds,
  ) async => ComicChipSelection(
    (await _request('ReadSelection', {
          'library_id': libraryId,
          'comic_ids': comicIds,
        }) as List<dynamic>)
        .map((v) => ComicChipSnapshot.fromJson(v as Map<String, dynamic>))
        .toList(growable: false),
  );
  Map<String, dynamic> _drafts(
    String libraryId,
    ComicChipSelection baseline,
    List<ComicChipDraft> drafts,
  ) => {
    'library_id': libraryId,
    'baseline': baseline.comics.map((c) => c.toJson()).toList(),
    'drafts': drafts.map((d) => d.toJson()).toList(),
  };
  @override
  Future<ComicChipPreview> previewDrafts(
    String libraryId,
    ComicChipSelection baseline,
    List<ComicChipDraft> drafts,
  ) async => ComicChipPreview.fromJson(
    await _request('PreviewDrafts', _drafts(libraryId, baseline, drafts))
        as Map<String, dynamic>,
  );
  @override
  Future<ComicChipPreview> applyDrafts(
    String libraryId,
    ComicChipSelection baseline,
    List<ComicChipDraft> drafts, {
    required bool confirmed,
  }) async => ComicChipPreview.fromJson(
    await _request('ApplyDrafts', {
      ..._drafts(libraryId, baseline, drafts),
      'confirmed': confirmed,
    }) as Map<String, dynamic>,
  );
}
