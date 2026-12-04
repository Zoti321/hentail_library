import 'package:hentai_library/core/async/queued_state_writer.dart';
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
  late final QueuedStateWriter<LibraryBrowseShellPreferences> _writer =
      QueuedStateWriter(
        onChanged: (updated) {
          if (ref.mounted) {
            state = AsyncData<LibraryBrowseShellPreferences>(updated);
          }
        },
      );

  LibraryBrowsePreferencesRepository get _preferences =>
      ref.read(libraryBrowsePreferencesRepositoryProvider);

  @override
  Future<LibraryBrowseShellPreferences> build() =>
      _writer.load(_preferences.loadShellPreferences());

  Future<void> setPreferLibraryRootSeries(bool value) {
    final LibraryBrowsePreferencesRepository preferences = _preferences;
    return _writer.write(
      (current) => current.copyWith(preferLibraryRootSeries: value),
      persist: () => preferences.savePreferLibraryRootSeries(value),
    );
  }

  Future<void> setDefaultLibraryDisplayTarget(LibraryDisplayTarget target) {
    final LibraryBrowsePreferencesRepository preferences = _preferences;
    return _writer.write(
      (current) => current.copyWith(defaultLibraryDisplayTarget: target),
      persist: () => preferences.saveDefaultLibraryDisplayTarget(target),
    );
  }
}
