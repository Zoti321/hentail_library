import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_query_intent_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/misc.dart' show Override;

import 'support/fake_library_browse_shell_preferences_repository.dart';

void main() {
  test('LibraryQueryIntent seeds displayTarget from Default library display target', () async {
    final FakeLibraryBrowseShellPreferencesRepository preferences =
        FakeLibraryBrowseShellPreferencesRepository(
          initial: const LibraryBrowseShellPreferences(
            defaultLibraryDisplayTarget: LibraryDisplayTarget.series,
          ),
        );
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
          preferences,
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(libraryBrowseShellPreferencesProvider.future);

    expect(
      container.read(libraryQueryIntentProvider).displayTarget,
      LibraryDisplayTarget.series,
    );
  });

  test(
    'changing Default library display target updates the current displayTarget',
    () async {
      final FakeLibraryBrowseShellPreferencesRepository preferences =
          FakeLibraryBrowseShellPreferencesRepository();
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
            preferences,
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(libraryBrowseShellPreferencesProvider.future);
      container.read(libraryQueryIntentProvider);

      await container
          .read(libraryBrowseShellPreferencesProvider.notifier)
          .setDefaultLibraryDisplayTarget(LibraryDisplayTarget.series);
      await container.pump();

      expect(
        container.read(libraryQueryIntentProvider).displayTarget,
        LibraryDisplayTarget.series,
      );
    },
  );

  test('resetFilter restores Default library display target', () async {
    final FakeLibraryBrowseShellPreferencesRepository preferences =
        FakeLibraryBrowseShellPreferencesRepository(
          initial: const LibraryBrowseShellPreferences(
            defaultLibraryDisplayTarget: LibraryDisplayTarget.series,
          ),
        );
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
          preferences,
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(libraryBrowseShellPreferencesProvider.future);

    final LibraryQueryIntentNotifier intent = container.read(
      libraryQueryIntentProvider.notifier,
    );
    intent.setDisplayTarget(LibraryDisplayTarget.comics);
    intent.resetFilter();

    expect(
      container.read(libraryQueryIntentProvider).displayTarget,
      LibraryDisplayTarget.series,
    );
    expect(container.read(libraryQueryIntentProvider).comicKeyword, isEmpty);
    expect(container.read(libraryQueryIntentProvider).seriesKeyword, isEmpty);
  });

  testWidgets('commitKeyword applies immediately and trims', (
    WidgetTester tester,
  ) async {
    final FakeLibraryBrowseShellPreferencesRepository preferences =
        FakeLibraryBrowseShellPreferencesRepository();
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
          preferences,
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(libraryBrowseShellPreferencesProvider.future);
    final LibraryQueryIntentNotifier intent = container.read(
      libraryQueryIntentProvider.notifier,
    );

    intent.commitKeyword('  foo  ');
    expect(container.read(libraryQueryIntentProvider).comicKeyword, 'foo');

    intent.setFilterQuery('pending');
    intent.clearKeyword();
    expect(container.read(libraryQueryIntentProvider).comicKeyword, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(libraryQueryIntentProvider).comicKeyword, isEmpty);
  });
}
