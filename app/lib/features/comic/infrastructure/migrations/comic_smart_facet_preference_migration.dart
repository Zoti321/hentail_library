import 'package:hentai_library/features/comic/infrastructure/preferences/comic_smart_facet_preference_storage.dart';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Transfers legacy fields only when owner keys are absent, then removes them.
Future<void> migrateComicSmartFacetMatchPreference(SharedPreferences prefs) =>
    AppSettingJsonStorage.update(prefs, (aggregate) async {
      if (!prefs.containsKey(kComicSmartFacetMatchStorageKey)) {
        final Object? value = aggregate['smartFacetMatchEnabled'];
        if (value is bool) {
          if (!await prefs.setBool(kComicSmartFacetMatchStorageKey, value)) {
            throw StateError('Failed to migrate smartFacetMatchEnabled');
          }
        }
      }
      aggregate.remove('smartFacetMatchEnabled');
    });
