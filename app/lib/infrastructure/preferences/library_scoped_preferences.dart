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

  Future<void> setString(String key, String value) =>
      checkPreferenceWrite(key, _prefs.setString(_prefix + key, value));
  Future<void> setStringList(String key, List<String> value) =>
      checkPreferenceWrite(key, _prefs.setStringList(_prefix + key, value));
  Future<void> setBool(String key, bool value) =>
      checkPreferenceWrite(key, _prefs.setBool(_prefix + key, value));
  Future<void> setInt(String key, int value) =>
      checkPreferenceWrite(key, _prefs.setInt(_prefix + key, value));
  Future<void> remove(String key) async {
    if (containsKey(key)) {
      await checkPreferenceWrite(key, _prefs.remove(_prefix + key));
    }
  }

  /// Each owner retires its legacy keys once, even on a fresh install.
  static Future<void> migrate(
    SharedPreferences prefs,
    Iterable<String> libraryIds,
    Iterable<String> keys, {
    required String completionKey,
    Future<void> Function()? prepare,
  }) async {
    final checkpoint = prefs.get(completionKey);
    if (checkpoint == true) return;
    try {
      // Keep the original IDs until the final write replaces them with true.
      // A retry after restart must exclude both new and deleted Libraries.
      final current = libraryIds.toSet();
      if (checkpoint is List) {
        current.retainAll(checkpoint.cast<String>());
      } else {
        await checkPreferenceWrite(
          completionKey,
          prefs.setStringList(completionKey, current.toList()),
        );
      }
      if (prepare != null) await prepare();
      final legacy = keys.where(prefs.containsKey).toList();
      for (final id in current) {
        final target = LibraryScopedPreferences(prefs, id);
        for (final key in legacy) {
          if (target.containsKey(key)) continue;
          await switch (prefs.get(key)) {
            final String value => target.setString(key, value),
            final bool value => target.setBool(key, value),
            final int value => target.setInt(key, value),
            final List<Object?> value => target.setStringList(
              key,
              value.cast<String>(),
            ),
            _ => throw StateError('Unsupported preference type for $key'),
          };
        }
      }
      for (final key in legacy) {
        await checkPreferenceWrite(key, prefs.remove(key));
      }
      await checkPreferenceWrite(
        completionKey,
        prefs.setBool(completionKey, true),
      );
    } catch (_) {
      // SharedPreferences updates its cache before the platform confirms a write.
      // A retry must only skip values that reached persistent storage.
      await prefs.reload();
      rethrow;
    }
  }
}

Future<void> checkPreferenceWrite(String key, Future<bool> write) async {
  if (!await write) throw StateError('Could not persist preference $key');
}
