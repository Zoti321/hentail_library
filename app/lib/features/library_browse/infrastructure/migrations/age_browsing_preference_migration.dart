import 'package:hentai_library/features/library_browse/infrastructure/preferences/age_browsing_preference_storage.dart';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Transfers legacy fields only when owner keys are absent, then removes them.
Future<void> migrateAgeBrowsingPreferences(SharedPreferences prefs) =>
    AppSettingJsonStorage.update(prefs, (aggregate) async {
      if (!prefs.containsKey(kHealthyModeStorageKey)) {
        final Object? value = aggregate['healthyMode'];
        if (value is bool) {
          if (!await prefs.setBool(kHealthyModeStorageKey, value)) {
            throw StateError('Failed to migrate healthyMode');
          }
        }
      }
      aggregate.remove('healthyMode');
    });
