import 'package:eromi/shared/domain/library/chip_browse.dart';

import 'package:collection/collection.dart';

import 'chip_catalog.dart';
import 'chip_catalog_repository.dart';

export 'package:eromi/shared/domain/library/chip_browse.dart';

class ChipRedirects {
  const ChipRedirects({required this.chips, required this.catalogs});
  final Map<int, int> chips;
  final Map<int, int> catalogs;
}

typedef LegacyChipFilter = (String, ChipMode, Set<String>);

class ChipBrowseIndex {
  const ChipBrowseIndex({
    required this.catalogs,
    required this.chips,
    required this.redirects,
  });
  final List<ChipCatalog> catalogs;
  final List<MetadataChip> chips;
  final ChipRedirects redirects;
  static Future<ChipBrowseIndex> load(ChipCatalogRepository repository) async =>
      ChipBrowseIndex(
        catalogs: await repository.listCatalogs(),
        chips: await repository.listChips(),
        redirects: await repository.browseRedirects(),
      );

  ChipBrowse restore(
    ChipBrowse value, {
    List<LegacyChipFilter> legacy = const [],
  }) {
    final catalogsById = {for (final c in catalogs) c.id: c};
    final byId = {for (final c in chips) c.id: c};
    final buckets = <(int, ChipMode), Set<int>>{};
    int? catalog(int? id) {
      final next = redirects.catalogs[id] ?? id;
      return catalogsById.containsKey(next) ? next : null;
    }

    for (final f in value.filters) {
      if (f.mode == ChipMode.unassigned) {
        if (catalog(f.catalogId) case final id?) buckets[(id, f.mode)] = {};
        continue;
      }
      for (final id in f.ids) {
        if (byId[redirects.chips[id] ?? id] case final chip?) {
          (buckets[(chip.catalogId, f.mode)] ??= {}).add(chip.id);
        }
      }
    }
    for (final (semantic, mode, names) in legacy) {
      final id = catalogs.firstWhereOrNull((c) => c.semantic == semantic)?.id;
      if (id == null) continue;
      if (mode == ChipMode.unassigned) {
        buckets[(id, mode)] = {};
        continue;
      }
      for (final name in names) {
        final options = chips.where((c) => c.catalogId == id);
        final chip =
            options.firstWhereOrNull((c) => c.name == name.trim()) ??
            options.firstWhereOrNull(
              (c) => c.name.toLowerCase() == name.trim().toLowerCase(),
            );
        if (chip != null) (buckets[(id, mode)] ??= {}).add(chip.id);
      }
    }
    return ChipBrowse(
      filters: [
        for (final e in buckets.entries)
          ChipCondition(e.key.$1, e.key.$2, e.value),
      ],
      groupCatalogId: catalog(value.groupCatalogId),
    );
  }
}
