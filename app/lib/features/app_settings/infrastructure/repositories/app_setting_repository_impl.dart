import 'dart:convert';
import 'dart:io';

import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:hentai_library/shared/application/logging/app_log.dart';
import 'package:hentai_library/features/app_settings/infrastructure/repositories/app_setting_storage.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting_migration.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting_repository.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Legacy settings.json access for tests and production.
abstract class LegacySettingsJsonFile {
  Future<bool> exists();

  Future<String> readAsString();

  Future<void> delete();
}

class _ApplicationSupportLegacySettingsJsonFile
    implements LegacySettingsJsonFile {
  static const String fileName = 'settings.json';

  @override
  Future<bool> exists() async => (await _file()).exists();

  @override
  Future<String> readAsString() async => (await _file()).readAsString();

  @override
  Future<void> delete() async {
    final File file = await _file();
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, fileName));
  }
}

class AppSettingRepositoryImpl implements AppSettingRepository {
  AppSettingRepositoryImpl({this._sharedPreferences, this._legacySettingsFile});

  final SharedPreferences? _sharedPreferences;
  final LegacySettingsJsonFile? _legacySettingsFile;

  Future<SharedPreferences> _prefs() async =>
      _sharedPreferences ?? await SharedPreferences.getInstance();

  Future<LegacySettingsJsonFile> _legacyFile() async =>
      _legacySettingsFile ?? _ApplicationSupportLegacySettingsJsonFile();

  @override
  Future<AppSetting> load() async {
    try {
      final SharedPreferences prefs = await _prefs();
      if (!prefs.containsKey(AppSettingStorageKeys.aggregateJson)) {
        await _importLegacySettingsJsonIfPresent(prefs);
      }
      final String? raw = prefs.getString(AppSettingStorageKeys.aggregateJson);
      AppSetting setting;
      if (raw == null || raw.isEmpty) {
        setting = defaultSettings();
      } else {
        final Map<String, dynamic> json =
            jsonDecode(raw) as Map<String, dynamic>;
        setting = AppSetting.fromJson(json);
      }
      return setting;
    } catch (e, st) {
      logError(AppLog.dataRepo('app_setting'), '加载设置失败，已回退默认值', e, st);
      return defaultSettings();
    }
  }

  @override
  Future<void> save(AppSetting setting) async {
    try {
      final SharedPreferences prefs = await _prefs();
      await AppSettingJsonStorage.update(prefs, (aggregate) {
        // Owner migrations may not have consumed their legacy fields yet.
        aggregate.addAll(setting.toJson());
        return Future<void>.value();
      });
    } catch (e, st) {
      logError(AppLog.dataRepo('app_setting'), '保存设置失败', e, st);
      rethrow;
    }
  }

  @override
  Future<bool?> peekLegacyAutoScan() async {
    try {
      final Map<String, dynamic>? raw = await _readLegacyJsonMap();
      if (raw != null) {
        return legacyAutoScanFromJson(raw);
      }
      final SharedPreferences prefs = await _prefs();
      if (!prefs.containsKey(AppSettingStorageKeys.legacyImportAutoScan)) {
        return null;
      }
      return prefs.getBool(AppSettingStorageKeys.legacyImportAutoScan);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<({Object? enabledFormatGroups})?>
  peekLegacyResourceFormatPayload() async {
    try {
      final Map<String, dynamic>? raw = await _readLegacyJsonMap();
      if (raw != null) {
        return legacyResourceFormatPayloadFromJson(raw);
      }
      final SharedPreferences prefs = await _prefs();
      final String? staged = prefs.getString(
        AppSettingStorageKeys.legacyImportResourceFormatCategories,
      );
      if (staged == null || staged.isEmpty) {
        return null;
      }
      final Object? decoded = jsonDecode(staged);
      return (enabledFormatGroups: decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> clearLegacyImportPayload() async {
    final SharedPreferences prefs = await _prefs();
    await prefs.remove(AppSettingStorageKeys.legacyImportAutoScan);
    await prefs.remove(
      AppSettingStorageKeys.legacyImportResourceFormatCategories,
    );
  }

  Future<void> _importLegacySettingsJsonIfPresent(
    SharedPreferences prefs,
  ) async {
    final LegacySettingsJsonFile legacyFile = await _legacyFile();
    if (!await legacyFile.exists()) {
      return;
    }
    final String jsonStr = await legacyFile.readAsString();
    final Map<String, dynamic> raw =
        jsonDecode(jsonStr) as Map<String, dynamic>;

    final bool? legacyAutoScan = legacyAutoScanFromJson(raw);
    if (legacyAutoScan != null) {
      await prefs.setBool(
        AppSettingStorageKeys.legacyImportAutoScan,
        legacyAutoScan,
      );
    }
    final ({Object? enabledFormatGroups}) legacyGroups =
        legacyResourceFormatPayloadFromJson(raw);
    await prefs.setString(
      AppSettingStorageKeys.legacyImportResourceFormatCategories,
      jsonEncode(legacyGroups.enabledFormatGroups),
    );

    final AppSetting setting = AppSetting.fromJson(raw);
    await AppSettingJsonStorage.update(prefs, (aggregate) {
      aggregate.addAll(<String, dynamic>{...raw, ...setting.toJson()});
      return Future<void>.value();
    });
    await legacyFile.delete();
  }

  Future<Map<String, dynamic>?> _readLegacyJsonMap() async {
    final LegacySettingsJsonFile legacyFile = await _legacyFile();
    if (!await legacyFile.exists()) {
      return null;
    }
    final String jsonStr = await legacyFile.readAsString();
    return jsonDecode(jsonStr) as Map<String, dynamic>;
  }

  static AppSetting defaultSettings() => AppSetting();
}
