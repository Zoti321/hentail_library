import 'package:hentai_library/features/home/infrastructure/preferences/home_probe_preference_storage.dart';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Transfers legacy fields only when owner keys are absent, then removes them.
Future<void> migrateHomeProbePreferences(SharedPreferences prefs) =>
    AppSettingJsonStorage.update(prefs, (aggregate) async {
      if (!prefs.containsKey(kHomeProbeHintsStorageKey)) {
        final Object? value = aggregate['libraryResourceProbeHintsEnabled'];
        if (value is bool) {
          if (!await prefs.setBool(kHomeProbeHintsStorageKey, value)) {
            throw StateError(
              'Failed to migrate libraryResourceProbeHintsEnabled',
            );
          }
        }
      }
      aggregate.remove('libraryResourceProbeHintsEnabled');
    });
