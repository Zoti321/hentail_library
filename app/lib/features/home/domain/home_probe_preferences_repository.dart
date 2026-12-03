import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';

abstract interface class HomeProbePreferencesRepository {
  Future<HomeProbePreferences> load();
  Future<void> saveHintsEnabled(bool value);
}
