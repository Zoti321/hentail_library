import 'package:hentai_library/features/library_browse/infrastructure/preferences/library_browse_shell_preference_storage.dart';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Transfers legacy fields only when owner keys are absent, then removes them.
Future<void> migrateLibraryBrowseShellPreferences(SharedPreferences prefs) =>
    AppSettingJsonStorage.update(prefs, (aggregate) async {
      if (!prefs.containsKey(
        LibraryBrowseShellPreferenceStorage.preferLibraryRootSeriesKey,
      )) {
        final Object? value = aggregate['preferLibraryRootSeries'];
        if (value is bool) {
          if (!await prefs.setBool(
            LibraryBrowseShellPreferenceStorage.preferLibraryRootSeriesKey,
            value,
          )) {
            throw StateError('Failed to migrate preferLibraryRootSeries');
          }
        }
      }
      aggregate.remove('preferLibraryRootSeries');
      if (!prefs.containsKey(
        LibraryBrowseShellPreferenceStorage.defaultDisplayTargetKey,
      )) {
        final Object? value = aggregate['defaultLibraryDisplayTarget'];
        if (value is String && (value == 'comics' || value == 'series')) {
          if (!await prefs.setString(
            LibraryBrowseShellPreferenceStorage.defaultDisplayTargetKey,
            value,
          )) {
            throw StateError('Failed to migrate defaultLibraryDisplayTarget');
          }
        }
      }
      aggregate.remove('defaultLibraryDisplayTarget');
    });
