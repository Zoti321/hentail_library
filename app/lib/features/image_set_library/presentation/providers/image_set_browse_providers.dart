import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_browse_preferences_repository.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:hentai_library/shared/presentation/providers/required_provider.dart';

typedef ImageSetCatalogPageQuery = Future<PagedImageSetCatalog> Function({
  required String libraryId,
  required PageRequest request,
  required ImageSetBrowsePreferences preferences,
});

final Provider<ImageSetBrowsePreferencesRepository>
imageSetBrowsePreferencesRepositoryProvider = requiredProvider(
  'imageSetBrowsePreferencesRepositoryProvider',
);

final Provider<ImageSetCatalogPageQuery> imageSetCatalogPageQueryProvider =
    requiredProvider('imageSetCatalogPageQueryProvider');

final imageSetBrowsePreferencesProvider = AsyncNotifierProvider.autoDispose
    .family<
      ImageSetBrowsePreferencesNotifier,
      ImageSetBrowsePreferences,
      String
    >(ImageSetBrowsePreferencesNotifier.new);

class ImageSetBrowsePreferencesNotifier
    extends AsyncNotifier<ImageSetBrowsePreferences> {
  ImageSetBrowsePreferencesNotifier(this.libraryId);

  final String libraryId;

  ImageSetBrowsePreferencesRepository get _repository =>
      ref.read(imageSetBrowsePreferencesRepositoryProvider);

  @override
  Future<ImageSetBrowsePreferences> build() => _repository.load(libraryId);

  Future<void> replace(ImageSetBrowsePreferences next) async {
    state = AsyncData<ImageSetBrowsePreferences>(next);
    await _repository.save(libraryId, next);
  }

  Future<void> reset() async {
    final previous = state;
    await _repository.reset(libraryId);
    if (!ref.mounted || !identical(state, previous)) return;
    state = const AsyncData<ImageSetBrowsePreferences>(
      ImageSetBrowsePreferences.defaults,
    );
  }
}

final imageSetCatalogPageIndexProvider =
    NotifierProvider<ImageSetCatalogPageIndexNotifier, Map<String, int>>(
      ImageSetCatalogPageIndexNotifier.new,
    );

class ImageSetCatalogPageIndexNotifier extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const <String, int>{};

  int pageFor(String libraryId) => state[libraryId] ?? 1;

  void setPage(String libraryId, int page) {
    final int next = page < 1 ? 1 : page;
    state = <String, int>{...state, libraryId: next};
  }
}

final imageSetCatalogPageProvider = FutureProvider.autoDispose
    .family<PagedImageSetCatalog, String>((Ref ref, String libraryId) async {
      ref.watch(libraryRevisionStateProvider.select((s) => s.revision));
      final ImageSetBrowsePreferences preferences = await ref.watch(
        imageSetBrowsePreferencesProvider(libraryId).future,
      );
      final int page = ref.watch(
        imageSetCatalogPageIndexProvider.select(
          (Map<String, int> pages) => pages[libraryId] ?? 1,
        ),
      );
      return ref.watch(imageSetCatalogPageQueryProvider)(
        libraryId: libraryId,
        request: pageRequest(page: page, pageSize: preferences.pageSize),
        preferences: preferences,
      );
    });
