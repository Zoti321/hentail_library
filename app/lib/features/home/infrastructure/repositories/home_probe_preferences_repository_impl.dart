import 'package:hentai_library/features/home/infrastructure/preferences/home_probe_preference_storage.dart';
import 'package:hentai_library/features/home/infrastructure/migrations/home_probe_preference_migration.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeProbePreferencesRepositoryImpl
    implements HomeProbePreferencesRepository {
  const HomeProbePreferencesRepositoryImpl();

  Future<SharedPreferences> _prefsWithMigration() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await migrateHomeProbePreferences(prefs);
    return prefs;
  }

  @override
  Future<HomeProbePreferences> load() async {
    final SharedPreferences prefs = await _prefsWithMigration();
    return HomeProbePreferences(
      hintsEnabled:
          prefs.getBool(kHomeProbeHintsStorageKey) ??
          HomeProbePreferences.defaultHintsEnabled,
    );
  }

  @override
  Future<void> saveHintsEnabled(bool value) async {
    final SharedPreferences prefs = await _prefsWithMigration();
    if (value == HomeProbePreferences.defaultHintsEnabled) {
      await prefs.remove(kHomeProbeHintsStorageKey);
    } else {
      await prefs.setBool(kHomeProbeHintsStorageKey, value);
    }
  }
}
