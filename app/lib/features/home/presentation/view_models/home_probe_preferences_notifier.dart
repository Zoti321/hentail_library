import 'package:hentai_library/core/async/queued_state_writer.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences_repository.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_probe_preferences_notifier.g.dart';

/// Home library resource probe hint preference.
@Riverpod(keepAlive: true)
class HomeProbePreferencesNotifier extends _$HomeProbePreferencesNotifier {
  late final QueuedStateWriter<HomeProbePreferences> _writer =
      QueuedStateWriter(
        onChanged: (updated) {
          if (ref.mounted) {
            state = AsyncData<HomeProbePreferences>(updated);
          }
        },
      );

  HomeProbePreferencesRepository get _preferences =>
      ref.read(homeProbePreferencesRepositoryProvider);

  @override
  Future<HomeProbePreferences> build() => _writer.load(_preferences.load());

  Future<void> setHintsEnabled(bool value) {
    final HomeProbePreferencesRepository preferences = _preferences;
    return _writer.write(
      (current) => current.copyWith(hintsEnabled: value),
      persist: () => preferences.saveHintsEnabled(value),
    );
  }
}
