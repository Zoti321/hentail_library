import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_smart_facet_preferences_repository.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_smart_facet_preferences_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'comic_smart_facet_preferences_notifier.g.dart';

/// Comic Smart facet match preference (metadata form candidate ranking).
@Riverpod(keepAlive: true)
class ComicSmartFacetPreferencesNotifier
    extends _$ComicSmartFacetPreferencesNotifier {
  ComicSmartFacetPreferencesRepository get _preferences =>
      ref.read(comicSmartFacetPreferencesRepositoryProvider);

  @override
  Future<ComicSmartFacetPreferences> build() => _preferences.load();

  void _apply(ComicSmartFacetPreferences updated) {
    state = AsyncData<ComicSmartFacetPreferences>(updated);
  }

  Future<void> setEnabled(bool value) async {
    _apply((await future).copyWith(enabled: value));
    await _preferences.saveEnabled(value);
  }
}
