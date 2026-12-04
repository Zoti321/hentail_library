import 'package:hentai_library/core/async/queued_state_writer.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'age_browsing_preferences_notifier.g.dart';

/// Age browsing policy preferences (Healthy mode).
@Riverpod(keepAlive: true)
class AgeBrowsingPreferencesNotifier extends _$AgeBrowsingPreferencesNotifier {
  late final QueuedStateWriter<AgeBrowsingPreferences> _writer =
      QueuedStateWriter(
        onChanged: (updated) {
          if (ref.mounted) {
            state = AsyncData<AgeBrowsingPreferences>(updated);
          }
        },
      );

  LibraryBrowsePreferencesRepository get _preferences =>
      ref.read(libraryBrowsePreferencesRepositoryProvider);

  @override
  Future<AgeBrowsingPreferences> build() =>
      _writer.load(_preferences.loadAgeBrowsingPreferences());

  Future<void> setHealthyMode(bool value) {
    final LibraryBrowsePreferencesRepository preferences = _preferences;
    return _writer.write(
      (current) => current.copyWith(healthyMode: value),
      persist: () => preferences.saveHealthyMode(value),
    );
  }
}
