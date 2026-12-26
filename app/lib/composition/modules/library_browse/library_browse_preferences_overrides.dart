import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:eromi/features/library_browse/presentation/browse/view_models/library_comic_filters_notifier.dart';
import 'package:eromi/features/comic_metadata/public/providers/comic_metadata_repository_providers.dart';
import 'package:eromi/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:eromi/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:riverpod/misc.dart' show Override;

List<Override> libraryBrowsePreferencesOverrides() => <Override>[
  applyChipBrowseFilterProvider.overrideWith(
    (ref) =>
        ({
          required libraryId,
          required catalogId,
          required chipId,
          required imageSet,
        }) async {
          final condition = ChipCondition(catalogId, ChipMode.any, {chipId});
          if (imageSet) {
            final provider = imageSetBrowsePreferencesProvider(libraryId);
            final keep = ref.listen(provider, (_, _) {});
            try {
              final current = await ref.read(provider.future);
              await ref
                  .read(provider.notifier)
                  .replace(
                    current.copyWith(
                      chips: current.chips.replace(catalogId, condition),
                    ),
                  );
              ref
                  .read(imageSetCatalogPageIndexProvider.notifier)
                  .setPage(libraryId, 1);
            } finally {
              keep.close();
            }
          } else {
            final provider = libraryComicFiltersProvider(libraryId);
            final current = await ref.read(provider.future);
            await ref
                .read(provider.notifier)
                .setChips(current.chips.replace(catalogId, condition));
          }
        },
  ),
  libraryBrowsePreferencesRepositoryProvider.overrideWith(
    (ref) => LibraryBrowsePreferencesRepositoryImpl(
      authors: ref.read(authorRepoProvider),
      loadChipIndex: () =>
          ChipBrowseIndex.load(ref.read(chipCatalogRepoProvider)),
    ),
  ),
];
