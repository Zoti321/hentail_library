import 'package:hentai_library/core/async/queued_state_writer.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_smart_facet_preferences_repository.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_smart_facet_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'comic_smart_facet_preferences_notifier.g.dart';

/// Comic Smart facet match preference (metadata form candidate ranking).
@Riverpod(keepAlive: true)
class ComicSmartFacetPreferencesNotifier
    extends _$ComicSmartFacetPreferencesNotifier {
  late final QueuedStateWriter<ComicSmartFacetPreferences> _writer =
      QueuedStateWriter(
        onChanged: (updated) {
          if (ref.mounted) {
            state = AsyncData<ComicSmartFacetPreferences>(updated);
          }
        },
      );

  ComicSmartFacetPreferencesRepository get _preferences =>
      ref.read(comicSmartFacetPreferencesRepositoryProvider);

  @override
  Future<ComicSmartFacetPreferences> build() =>
      _writer.load(_preferences.load());

  Future<void> setEnabled(bool value) {
    final ComicSmartFacetPreferencesRepository preferences = _preferences;
    return _writer.write(
      (current) => current.copyWith(enabled: value),
      persist: () => preferences.saveEnabled(value),
    );
  }
}
