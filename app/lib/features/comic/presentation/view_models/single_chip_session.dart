import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_metadata/public.dart';

final singleChipSessionProvider = Provider(
  (ref) =>
      (String id) =>
          SingleChipSession(id, () => ref.read(chipCatalogRepoProvider)),
);

/// Owned by the form, so tab switches cannot discard pending associations.
class SingleChipSession {
  SingleChipSession(this.id, this._read);
  final String id;
  final ChipCatalogRepository Function() _read;
  late final repository = _read();
  late final String library;
  late ComicChipSelection baseline;
  final locks = <int, bool>{};
  final pending = <int, Set<int>>{};
  List<ChipCatalog> catalogs = [];
  final chips = <int, MetadataChip>{};
  late final Future<void> ready = _load();

  Future<void> _load() async {
    library = await repository.selectionLibraryId(id);
    baseline = await repository.readSelection(library, [id]);
    catalogs = await repository.listCatalogs();
    for (final chip in await repository.listChips()) {
      chips[chip.id] = chip;
    }
  }

  ComicCatalogValue? initial(int catalog) => baseline.comics.single.catalogs
      .where((c) => c.catalogId == catalog)
      .firstOrNull;
  Set<int> selected(int catalog) =>
      pending[catalog] ?? {...?initial(catalog)?.chipIds};
  void update(int catalog, Set<int> ids) {
    if (setEquals(ids, {...?initial(catalog)?.chipIds})) {
      pending.remove(catalog);
    } else {
      pending[catalog] = ids;
    }
  }

  Future<void> save() async {
    if (pending.isEmpty) return;
    // Lock toggles and newly created catalogs change the complete snapshot.
    // Only rebase unrelated values, never overwrite a concurrently edited field.
    final current = await repository.readSelection(library, [id]);
    for (final key in pending.keys) {
      final now = current.comics.single.catalogs.firstWhere(
        (c) => c.catalogId == key,
      );
      if (!setEquals(now.chipIds.toSet(), {...?initial(key)?.chipIds})) {
        throw StateError('Catalog changed while editing');
      }
    }
    final preview = await repository.applyDrafts(library, current, [
      ComicChipDraft(
        comicId: id,
        catalogs: {for (final e in pending.entries) e.key: e.value.toList()},
      ),
    ], confirmed: true);
    baseline = preview.changes.isEmpty
        ? current
        : ComicChipSelection([preview.changes.single.after]);
    pending.clear();
  }
}
