import 'package:hentai_library/features/home/domain/home_probe_preference_migration.dart';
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
      hintsEnabled: HomeProbePreferences.fromStorage(
        prefs.getBool(HomeProbePreferences.storageKey),
      ),
    );
  }

  @override
  Future<void> saveHintsEnabled(bool value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (value == HomeProbePreferences.defaultHintsEnabled) {
      await prefs.remove(HomeProbePreferences.storageKey);
    } else {
      await prefs.setBool(HomeProbePreferences.storageKey, value);
    }
  }
}
