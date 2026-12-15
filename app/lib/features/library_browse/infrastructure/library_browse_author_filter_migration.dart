part of 'library_browse_preferences_repository_impl.dart';

/// Resolve names once, before the global keys are copied to every Library.
Future<void> _migrateLegacyAuthorFilter(
  SharedPreferences prefs,
  AuthorRepository authorRepository,
) async {
  if (!prefs.containsKey(_legacyAuthorIncludeStorageKey) &&
      !prefs.containsKey(_legacyAuthorExcludeStorageKey)) {
    return;
  }
  if (!prefs.containsKey(_authorIncludeStorageKey) &&
      !prefs.containsKey(_authorExcludeStorageKey)) {
    final selection = migrateAuthorFilterPreference(
      includeIds: null,
      excludeIds: null,
      legacyIncludeNames: prefs.getStringList(_legacyAuthorIncludeStorageKey),
      legacyExcludeNames: prefs.getStringList(_legacyAuthorExcludeStorageKey),
      includeModeName: prefs.getString(_authorIncludeModeStorageKey),
      authors: await authorRepository.listAll(),
    );
    if (selection.includeNames().isNotEmpty) {
      await checkPreferenceWrite(
        _authorIncludeStorageKey,
        prefs.setStringList(
          _authorIncludeStorageKey,
          selection.includeNamesToStorage(),
        ),
      );
    }
    if (selection.excludeNames().isNotEmpty) {
      await checkPreferenceWrite(
        _authorExcludeStorageKey,
        prefs.setStringList(
          _authorExcludeStorageKey,
          selection.excludeNamesToStorage(),
        ),
      );
    }
  }
  await checkPreferenceWrite(
    _legacyAuthorIncludeStorageKey,
    prefs.remove(_legacyAuthorIncludeStorageKey),
  );
  await checkPreferenceWrite(
    _legacyAuthorExcludeStorageKey,
    prefs.remove(_legacyAuthorExcludeStorageKey),
  );
}
