import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences_repository.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_probe_preferences_notifier.g.dart';

/// Home library resource probe hint preference.
@Riverpod(keepAlive: true)
class HomeProbePreferencesNotifier extends _$HomeProbePreferencesNotifier {
  HomeProbePreferencesRepository get _preferences =>
      ref.read(homeProbePreferencesRepositoryProvider);

  @override
  Future<HomeProbePreferences> build() => _preferences.load();

  void _apply(HomeProbePreferences updated) {
    state = AsyncData<HomeProbePreferences>(updated);
  }

  Future<void> setHintsEnabled(bool value) async {
    _apply((await future).copyWith(hintsEnabled: value));
    await _preferences.saveHintsEnabled(value);
  }
}
