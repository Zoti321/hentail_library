import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/comic/domain/comic_smart_facet_preferences.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_smart_facet_preferences_repository.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_smart_facet_preferences_provider.dart';
import 'package:hentai_library/features/comic/presentation/view_models/comic_smart_facet_preferences_notifier.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences_repository.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_preferences_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/domain/browse/age_browsing_preferences.dart';
import 'package:hentai_library/features/library_browse/domain/browse/library_browse_shell_preferences.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/age_browsing_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/browse/view_models/library_browse_shell_preferences_notifier.dart';
import 'package:hentai_library/features/library_browse/presentation/providers/library_browse_preferences_provider.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';

import '../../features/library_browse/presentation/browse/view_models/support/fake_library_browse_shell_preferences_repository.dart';

enum _Owner { comic, home, age, shell }

typedef _Harness = ({
  ProviderContainer container,
  Future<Object> Function() load,
  Future<void> Function(bool) set,
  bool Function() selected,
  void Function() invalidate,
});

void main() {
  for (final _Owner owner in _Owner.values) {
    group(owner.name, () {
      test(
        'edits accepted during initial loading remain visible after loading',
        () async {
          final storage = _Storage();
          final loadGate = Completer<void>();
          storage.loading = loadGate.future;
          final harness = _harness(owner, storage);
          addTearDown(harness.container.dispose);
          final loaded = harness.load();
          final first = harness.set(false);
          final second = harness.set(true);

          loadGate.complete();
          await loaded;
          await storage.started[0].future;
          await Future<void>.delayed(Duration.zero);
          expect(harness.selected(), isTrue);
          storage.completions[0].complete();
          await storage.started[1].future;
          storage.completions[1].complete();
          await Future.wait([first, second]);

          expect(harness.selected(), isTrue);
          expect(storage.writes, [false, true]);
        },
      );

      test('load failures reach every queued caller without writes', () async {
        final storage = _Storage();
        final loadGate = Completer<void>();
        storage.loading = loadGate.future;
        final harness = _harness(owner, storage);
        addTearDown(harness.container.dispose);
        final loadFailure = expectLater(
          harness.load(),
          throwsA(same(storage.failure)),
        );
        final first = expectLater(
          harness.set(true),
          throwsA(same(storage.failure)),
        );
        final second = expectLater(
          harness.set(false),
          throwsA(same(storage.failure)),
        );

        loadGate.completeError(storage.failure);
        await Future.wait([loadFailure, first, second]);

        expect(storage.writes, isEmpty);
      });

      for (final bool failFirst in [false, true]) {
        test(
          'keeps the latest selection while writes finish in order; failure=$failFirst',
          () async {
            final storage = _Storage();
            final harness = _harness(owner, storage);
            addTearDown(harness.container.dispose);
            await harness.load();

            final first = harness.set(true);
            final observed = expectLater(
              first,
              failFirst ? throwsA(same(storage.failure)) : completes,
            );
            final second = harness.set(false);
            await storage.started[0].future;
            await Future<void>.delayed(Duration.zero);

            expect(harness.selected(), isFalse);
            expect(storage.writes, [true]);
            if (failFirst) {
              storage.completions[0].completeError(storage.failure);
            } else {
              storage.completions[0].complete();
            }
            await observed;
            await storage.started[1].future;
            storage.completions[1].complete();
            await second;

            expect(storage.writes, [true, false]);
            expect(storage.maxActive, 1);
            expect(storage.value, isFalse);
            expect(harness.selected(), isFalse);
          },
        );
      }

      for (final bool duringLoad in [false, true]) {
        for (final bool fail in [false, true]) {
          test(
            'accepted write survives disposal during ${duringLoad ? 'load' : 'save'}; failure=$fail',
            () async {
              final storage = _Storage();
              final loadGate = Completer<void>();
              if (duringLoad) storage.loading = loadGate.future;
              final harness = _harness(owner, storage);
              if (!duringLoad) await harness.load();

              final write = harness.set(true);
              final observed = expectLater(
                write,
                fail ? throwsA(same(storage.failure)) : completes,
              );
              if (!duringLoad) await storage.started[0].future;
              harness.container.dispose();
              if (duringLoad) loadGate.complete();
              await storage.started[0].future;
              if (fail) {
                storage.completions[0].completeError(storage.failure);
              } else {
                storage.completions[0].complete();
              }
              await observed;

              expect(storage.writes, [true]);
              expect(storage.value, !fail);
            },
          );
        }
      }

      test(
        'new generation writes retain acceptance order across reloads',
        () async {
          final storage = _Storage();
          final loadGate = Completer<void>();
          storage.loading = loadGate.future;
          final harness = _harness(owner, storage);
          addTearDown(harness.container.dispose);
          final first = harness.set(true);
          storage.loading = null;
          harness.invalidate();
          await harness.load();
          final second = harness.set(false);
          await Future<void>.delayed(Duration.zero);
          expect(storage.writes, isEmpty);

          loadGate.complete();
          await storage.started[0].future;
          storage.completions[0].complete();
          await storage.started[1].future;
          storage.completions[1].complete();
          await Future.wait([first, second]);

          expect(storage.writes, [true, false]);
          expect(storage.maxActive, 1);
          expect(storage.value, isFalse);
          expect(harness.selected(), isFalse);
        },
      );

      test('an obsolete loading generation persists without publishing into the new one', () async {
        final storage = _Storage();
        final loadGate = Completer<void>();
        storage.loading = loadGate.future;
        final harness = _harness(owner, storage);
        final write = harness.set(true);
        storage.loading = null;
        harness.invalidate();
        await harness.load();
        expect(harness.selected(), isFalse);

        loadGate.complete();
        await storage.started[0].future;
        storage.completions[0].complete();
        await write;

        expect(storage.value, isTrue);
        expect(harness.selected(), isFalse);
        harness.container.dispose();
      });
    });
  }

  test(
    'simultaneous shell field edits merge both optimistic and persisted values',
    () async {
      final storage = _Storage();
      final repository = _BrowsePreferences(storage);
      final container = ProviderContainer(
        overrides: [
          libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
            repository,
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(libraryBrowseShellPreferencesProvider.future);
      final notifier = container.read(
        libraryBrowseShellPreferencesProvider.notifier,
      );

      final prefer = notifier.setPreferLibraryRootSeries(true);
      final target = notifier.setDefaultLibraryDisplayTarget(
        LibraryDisplayTarget.series,
      );
      await storage.started[0].future;
      await Future<void>.delayed(Duration.zero);
      const expected = LibraryBrowseShellPreferences(
        preferLibraryRootSeries: true,
        defaultLibraryDisplayTarget: LibraryDisplayTarget.series,
      );
      expect(
        container.read(libraryBrowseShellPreferencesProvider).requireValue,
        expected,
      );
      storage.completions[0].complete();
      await storage.started[1].future;
      storage.completions[1].complete();
      await Future.wait([prefer, target]);

      expect(await repository.loadShellPreferences(), expected);
    },
  );
}

_Harness _harness(_Owner owner, _Storage storage) {
  switch (owner) {
    case _Owner.comic:
      final container = ProviderContainer(
        overrides: [
          comicSmartFacetPreferencesRepositoryProvider.overrideWithValue(
            _ComicPreferences(storage),
          ),
        ],
      );
      final notifier = container.read(
        comicSmartFacetPreferencesProvider.notifier,
      );
      return (
        container: container,
        load: () => container.read(comicSmartFacetPreferencesProvider.future),
        set: notifier.setEnabled,
        selected: () => container
            .read(comicSmartFacetPreferencesProvider)
            .requireValue
            .enabled,
        invalidate: () =>
            container.invalidate(comicSmartFacetPreferencesProvider),
      );
    case _Owner.home:
      final container = ProviderContainer(
        overrides: [
          homeProbePreferencesRepositoryProvider.overrideWithValue(
            _HomePreferences(storage),
          ),
        ],
      );
      final notifier = container.read(homeProbePreferencesProvider.notifier);
      return (
        container: container,
        load: () => container.read(homeProbePreferencesProvider.future),
        set: notifier.setHintsEnabled,
        selected: () => container
            .read(homeProbePreferencesProvider)
            .requireValue
            .hintsEnabled,
        invalidate: () => container.invalidate(homeProbePreferencesProvider),
      );
    case _Owner.age:
      final container = ProviderContainer(
        overrides: [
          libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
            _BrowsePreferences(storage),
          ),
        ],
      );
      final notifier = container.read(ageBrowsingPreferencesProvider.notifier);
      return (
        container: container,
        load: () => container.read(ageBrowsingPreferencesProvider.future),
        set: notifier.setHealthyMode,
        selected: () => container
            .read(ageBrowsingPreferencesProvider)
            .requireValue
            .healthyMode,
        invalidate: () => container.invalidate(ageBrowsingPreferencesProvider),
      );
    case _Owner.shell:
      final container = ProviderContainer(
        overrides: [
          libraryBrowsePreferencesRepositoryProvider.overrideWithValue(
            _BrowsePreferences(storage),
          ),
        ],
      );
      final notifier = container.read(
        libraryBrowseShellPreferencesProvider.notifier,
      );
      return (
        container: container,
        load: () =>
            container.read(libraryBrowseShellPreferencesProvider.future),
        set: notifier.setPreferLibraryRootSeries,
        selected: () => container
            .read(libraryBrowseShellPreferencesProvider)
            .requireValue
            .preferLibraryRootSeries,
        invalidate: () =>
            container.invalidate(libraryBrowseShellPreferencesProvider),
      );
  }
}

class _Storage {
  bool value = false;
  int _active = 0;
  int maxActive = 0;
  Future<void>? loading;
  final StateError failure = StateError('storage unavailable');
  final List<bool> writes = [];
  final List<Completer<void>> started = List.generate(
    2,
    (_) => Completer<void>(),
  );
  final List<Completer<void>> completions = List.generate(
    2,
    (_) => Completer<void>(),
  );

  Future<void> waitForLoad() async {
    if (loading case final Future<void> pending) await pending;
  }

  Future<void> save(bool next) async {
    final int index = writes.length;
    writes.add(next);
    _active++;
    if (_active > maxActive) maxActive = _active;
    started[index].complete();
    try {
      await completions[index].future;
      value = next;
    } finally {
      _active--;
    }
  }
}

class _ComicPreferences implements ComicSmartFacetPreferencesRepository {
  _ComicPreferences(this.storage);
  final _Storage storage;

  @override
  Future<ComicSmartFacetPreferences> load() async {
    await storage.waitForLoad();
    return ComicSmartFacetPreferences(enabled: storage.value);
  }

  @override
  Future<void> saveEnabled(bool value) => storage.save(value);
}

class _HomePreferences implements HomeProbePreferencesRepository {
  _HomePreferences(this.storage);
  final _Storage storage;

  @override
  Future<HomeProbePreferences> load() async {
    await storage.waitForLoad();
    return HomeProbePreferences(hintsEnabled: storage.value);
  }

  @override
  Future<void> saveHintsEnabled(bool value) => storage.save(value);
}

class _BrowsePreferences extends FakeLibraryBrowseShellPreferencesRepository {
  _BrowsePreferences(this.storage)
    : super(
        initial: const LibraryBrowseShellPreferences(
          preferLibraryRootSeries: false,
        ),
      );
  final _Storage storage;

  @override
  Future<LibraryBrowseShellPreferences> loadShellPreferences() async {
    await storage.waitForLoad();
    return super.loadShellPreferences();
  }

  @override
  Future<AgeBrowsingPreferences> loadAgeBrowsingPreferences() async {
    await storage.waitForLoad();
    return AgeBrowsingPreferences(healthyMode: storage.value);
  }

  @override
  Future<void> saveHealthyMode(bool value) => storage.save(value);

  @override
  Future<void> savePreferLibraryRootSeries(bool value) async {
    await storage.save(value);
    await super.savePreferLibraryRootSeries(value);
  }

  @override
  Future<void> saveDefaultLibraryDisplayTarget(
    LibraryDisplayTarget target,
  ) async {
    await storage.save(target == LibraryDisplayTarget.series);
    await super.saveDefaultLibraryDisplayTarget(target);
  }
}
