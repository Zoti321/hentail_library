import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'restored preferences follow identities and preserve homonyms by semantic',
    () {
      final index = ChipBrowseIndex(
        catalogs: const [
          ChipCatalog(id: 2, name: 'Renamed', semantic: 'Tag'),
          ChipCatalog(id: 3, name: 'Style'),
        ],
        chips: [
          for (final (id, catalog) in [(20, 2), (30, 3)])
            MetadataChip.fromJson({
              'id': id,
              'catalog_id': catalog,
              'name': 'same',
              'description': '',
              'aliases': <Object?>[],
              'comic_ids': <Object?>[],
              'artwork_ids': <Object?>[],
            }),
        ],
        redirects: const ChipRedirects(chips: {10: 30}, catalogs: {1: 3}),
      );
      final value = ChipBrowse.decode(
        const ChipBrowse(
          filters: [
            ChipCondition(1, ChipMode.any, {10, 11}),
            ChipCondition(2, ChipMode.exclude, {40}),
          ],
          groupCatalogId: 1,
        ).encode(),
      );
      final restored = index.restore(
        value,
        legacy: [
          ('Tag', ChipMode.all, {'same'}),
        ],
      );
      expect(
        restored,
        const ChipBrowse(
          filters: [
            ChipCondition(3, ChipMode.any, {30}),
            ChipCondition(2, ChipMode.all, {20}),
          ],
          groupCatalogId: 3,
        ),
      );
    },
  );
}
