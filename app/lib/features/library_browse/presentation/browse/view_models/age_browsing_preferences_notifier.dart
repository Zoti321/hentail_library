import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'age_browsing_preferences_notifier.g.dart';

/// Age browsing policy preferences (Healthy mode).
@Riverpod(keepAlive: true)
class AgeBrowsingPreferencesNotifier extends _$AgeBrowsingPreferencesNotifier {
  LibraryBrowsePreferencesRepository get _preferences =>
      ref.read(libraryBrowsePreferencesRepositoryProvider);

  @override
  Future<AgeBrowsingPreferences> build() =>
      _preferences.loadAgeBrowsingPreferences();

  void _apply(AgeBrowsingPreferences updated) {
    state = AsyncData<AgeBrowsingPreferences>(updated);
  }

  Future<void> setHealthyMode(bool value) async {
    _apply((await future).copyWith(healthyMode: value));
    await _preferences.saveHealthyMode(value);
  }
}
