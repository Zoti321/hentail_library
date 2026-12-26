import 'dart:convert';

import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/domain/chip_browse.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog_repository.dart';
import 'package:eromi/src/rust/api/chip_catalog.dart' as frb;

typedef ChipCatalogTransport = Future<String> Function(String request);

class ChipCatalogRepositoryImpl implements ChipCatalogRepository {
  ChipCatalogRepositoryImpl({ChipCatalogTransport? transport})
    : _transport =
          transport ??
          ((request) => frb.chipCatalogRequestFrb(requestJson: request));
  final ChipCatalogTransport _transport;

  @override
  Future<List<Map<String, dynamic>>> sourceRules() async =>
      (await _request('SourceRules') as List<dynamic>)
          .cast<Map<String, dynamic>>();
  @override
  Future<void> configureSource(Map<String, dynamic> rule) async {
    await _request('ConfigureSource', {'rule': rule});
  }

  @override
  Future<Map<String, dynamic>> previewSource(
    Map<String, dynamic> proposal,
  ) async =>
      await _request('PreviewSource', {'proposal': proposal})
          as Map<String, dynamic>;
  @override
  Future<void> applySource(
    String operationId,
    Map<String, dynamic> plan, {
    required bool approved,
    required bool reviewedRemovals,
  }) async {
    await _request('ApplySource', {
      'operation_id': operationId,
      'plan': plan,
      'approved': approved,
      'reviewed_removals': reviewedRemovals,
    });
  }

  @override
  Future<void> undoSource(String operationId) async {
    await _request('UndoSource', {'operation_id': operationId});
  }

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
  Future<Map<int, int>> ownerChips(
    String kind,
    String id, {
    required bool showR18,
  }) async {
    final results = (await _request('OwnerChips', {
      'kind': kind,
      'id': id,
      'show_r18': showR18,
    }) as List<dynamic>).cast<Map<String, dynamic>>();
    return {
      for (final row in results) row['chip_id'] as int: row['count'] as int,
    };
  }

  @override
  Future<void> updateArtwork(
    String libraryId,
    String artworkId,
    Map<int, List<int>> catalogs,
  ) async {
    await _request('UpdateArtwork', {
      'library_id': libraryId,
      'artwork_id': artworkId,
      'catalogs': [
        for (final c in catalogs.entries)
          {'catalog_id': c.key, 'chip_ids': c.value},
      ],
    });
  }

  @override
  Future<ChipRedirects> browseRedirects() async {
    final data = await _request('BrowseRedirects') as Map<String, dynamic>;
    Map<int, int> ids(String key) => (data[key] as Map<String, dynamic>).map(
      (k, v) => MapEntry(int.parse(k), v as int),
    );
    return ChipRedirects(chips: ids('chips'), catalogs: ids('catalogs'));
  }

  @override
  Future<String> exportDictionary() async =>
      jsonEncode(await _request('ExportDictionary'));

  @override
  Future<void> importDictionary(String json, int? catalogId) async {
    await _request('ImportDictionary', {
      'payload': jsonDecode(json),
      'catalog_id': catalogId,
    });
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
  Future<void> updateCatalog(
    ChipCatalog catalog, {
    List<Map<String, dynamic>> singles = const [],
  }) async {
    await _request('UpdateCatalog', {
      'catalog': catalog.toJson(),
      'singles': singles,
    });
  }

  @override
  Future<List<ChipResource>> chipResources(
    int chipId, {
    required bool showR18,
  }) async =>
      (await _request('ChipResources', {'chip_id': chipId, 'show_r18': showR18})
              as List<dynamic>)
          .map((v) => ChipResource.fromJson(v as Map<String, dynamic>))
          .toList(growable: false);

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
  Future<String> selectionLibraryId(String comicId) async =>
      await _request('SelectionLibraryId', {'comic_id': comicId}) as String;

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
