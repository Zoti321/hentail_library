import 'package:hentai_library/features/comic/domain/comic_smart_facet_preference_migration.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_smart_facet_preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ComicSmartFacetPreferencesRepositoryImpl
    implements ComicSmartFacetPreferencesRepository {
  const ComicSmartFacetPreferencesRepositoryImpl();

  Future<SharedPreferences> _prefsWithMigration() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await migrateComicSmartFacetMatchPreference(prefs);
    return prefs;
  }

  @override
  Future<ComicSmartFacetPreferences> load() async {
    final SharedPreferences prefs = await _prefsWithMigration();
    return ComicSmartFacetPreferences(
      enabled: ComicSmartFacetPreferences.fromStorage(
        prefs.getBool(ComicSmartFacetPreferences.storageKey),
      ),
    );
  }

  @override
  Future<void> saveEnabled(bool value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (value == ComicSmartFacetPreferences.defaultEnabled) {
      await prefs.remove(ComicSmartFacetPreferences.storageKey);
    } else {
      await prefs.setBool(ComicSmartFacetPreferences.storageKey, value);
    }
  }
}
