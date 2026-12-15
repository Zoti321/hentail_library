import 'package:hentai_library/features/image_set_library/domain/image_set_catalog_query.dart';

/// Persists Image set library browse preferences (keys distinct from Comic/Series).
abstract interface class ImageSetBrowsePreferencesRepository {
  Future<void> migrateLegacy(Iterable<String> libraryIds);

  Future<ImageSetBrowsePreferences> load(String libraryId);

  Future<void> save(String libraryId, ImageSetBrowsePreferences preferences);

  Future<void> reset(String libraryId);
}
