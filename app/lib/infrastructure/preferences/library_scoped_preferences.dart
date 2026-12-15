import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the owner's existing field names and wire formats inside one Library.
final class LibraryScopedPreferences {
  LibraryScopedPreferences(this._prefs, String libraryId)
    : _prefix = 'library.${Uri.encodeComponent(libraryId)}.';

  final SharedPreferences _prefs;
  final String _prefix;

  bool containsKey(String key) => _prefs.containsKey(_prefix + key);
  String? getString(String key) => _prefs.getString(_prefix + key);
  List<String>? getStringList(String key) =>
      _prefs.getStringList(_prefix + key);
  bool? getBool(String key) => _prefs.getBool(_prefix + key);
  int? getInt(String key) => _prefs.getInt(_prefix + key);

  Future<bool> setString(String key, String value) =>
      _prefs.setString(_prefix + key, value);
  Future<bool> setStringList(String key, List<String> value) =>
      _prefs.setStringList(_prefix + key, value);
  Future<bool> setBool(String key, bool value) =>
      _prefs.setBool(_prefix + key, value);
  Future<bool> setInt(String key, int value) =>
      _prefs.setInt(_prefix + key, value);
  Future<bool> remove(String key) =>
      containsKey(key) ? _prefs.remove(_prefix + key) : Future.value(true);

  /// Only retire the shared keys after every destination has been seeded.
  /// A retry preserves scoped values written before an interrupted upgrade.
  static Future<void> migrate(
    SharedPreferences prefs,
    Iterable<String> libraryIds,
    Iterable<String> keys,
  ) async {
    final legacy = keys.where(prefs.containsKey).toList();
    if (legacy.isEmpty) return;
    for (final id in libraryIds) {
      final target = LibraryScopedPreferences(prefs, id);
      for (final key in legacy) {
        if (target.containsKey(key)) continue;
        final written = await switch (prefs.get(key)) {
          final String value => target.setString(key, value),
          final bool value => target.setBool(key, value),
          final int value => target.setInt(key, value),
          final List<Object?> value => target.setStringList(
            key,
            value.cast<String>(),
          ),
          _ => throw StateError('Unsupported preference type for $key'),
        };
        if (!written) throw StateError('Could not migrate $key');
      }
    }
    for (final key in legacy) {
      await prefs.remove(key);
    }
  }
}
