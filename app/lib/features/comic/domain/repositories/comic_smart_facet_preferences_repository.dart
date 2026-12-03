import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';

abstract interface class ComicSmartFacetPreferencesRepository {
  Future<ComicSmartFacetPreferences> load();
  Future<void> saveEnabled(bool value);
}
