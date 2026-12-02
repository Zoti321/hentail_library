import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_preferences_repository.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'library_browse_shell_preferences_notifier.g.dart';

/// Library browse shell preferences (default tab + prefer root series).
@Riverpod(keepAlive: true)
class LibraryBrowseShellPreferencesNotifier
    extends _$LibraryBrowseShellPreferencesNotifier {
  LibraryBrowsePreferencesRepository get _preferences =>
      ref.read(libraryBrowsePreferencesRepositoryProvider);

  @override
  Future<LibraryBrowseShellPreferences> build() =>
      _preferences.loadShellPreferences();

  void _apply(LibraryBrowseShellPreferences updated) {
    state = AsyncData<LibraryBrowseShellPreferences>(updated);
  }

  Future<void> setPreferLibraryRootSeries(bool value) async {
    _apply((await future).copyWith(preferLibraryRootSeries: value));
    await _preferences.savePreferLibraryRootSeries(value);
  }

  Future<void> setDefaultLibraryDisplayTarget(
    LibraryDisplayTarget target,
  ) async {
    _apply((await future).copyWith(defaultLibraryDisplayTarget: target));
    await _preferences.saveDefaultLibraryDisplayTarget(target);
  }
}
