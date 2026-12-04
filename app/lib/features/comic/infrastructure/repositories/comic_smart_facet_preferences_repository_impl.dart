import 'package:hentai_library/features/comic/infrastructure/preferences/comic_smart_facet_preference_storage.dart';
import 'package:hentai_library/features/comic/infrastructure/migrations/comic_smart_facet_preference_migration.dart';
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
      enabled:
          prefs.getBool(kComicSmartFacetMatchStorageKey) ??
          ComicSmartFacetPreferences.defaultEnabled,
    );
  }

  @override
  Future<void> saveEnabled(bool value) async {
    final SharedPreferences prefs = await _prefsWithMigration();
    if (value == ComicSmartFacetPreferences.defaultEnabled) {
      await prefs.remove(kComicSmartFacetMatchStorageKey);
    } else {
      await prefs.setBool(kComicSmartFacetMatchStorageKey, value);
    }
  }
}
