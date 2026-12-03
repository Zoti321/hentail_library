import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/home/domain/home_library_stat.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/domain/home_page_repository.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences.dart';
import 'package:hentai_library/features/home/domain/home_probe_preferences_repository.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_providers.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_visibility_provider.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_preferences_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_coordinator_notifier.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_preferences_notifier.dart';
import 'package:hentai_library/features/home/domain/home_probe_library.dart';
import 'package:hentai_library/features/home/presentation/providers/home_probe_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    HomeProbeCoordinator.idleDelayForTests = Duration.zero;
    HomeProbeCoordinator.probeDebounceForTests = Duration.zero;
  });

  tearDown(() {
    HomeProbeCoordinator.idleDelayForTests = null;
    HomeProbeCoordinator.probeDebounceForTests = const Duration(minutes: 15);
  });

  testWidgets('default preference off skips probe', (tester) async {
    final fakeRepo = _FakeHomePageRepository();
    final container = ProviderContainer(
      overrides: [
        homePageRepoProvider.overrideWithValue(fakeRepo),
        homeProbePreferencesRepositoryProvider.overrideWithValue(
          const _FakeProbePrefs(HomeProbePreferences()),
        ),
        homeProbeLibrariesProvider.overrideWithValue(_sampleLibraries),
        homeProbeScanRunningProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    container.read(homePageVisibleProvider.notifier).setVisible(true);
    container.read(homeProbeCoordinatorProvider);
    await tester.pump();
    await _pumpIdleTasks(tester);
    expect(fakeRepo.probeCalls, 0);
  });

  testWidgets('when enabled and home visible runs probe', (tester) async {
    final fakeRepo = _FakeHomePageRepository();
    final container = ProviderContainer(
      overrides: [
        homePageRepoProvider.overrideWithValue(fakeRepo),
        homeProbePreferencesRepositoryProvider.overrideWithValue(
          const _FakeProbePrefs(
            HomeProbePreferences(hintsEnabled: true),
          ),
        ),
        homeProbeLibrariesProvider.overrideWithValue(_sampleLibraries),
        homeProbeScanRunningProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    container.read(homePageVisibleProvider.notifier).setVisible(true);
    await container.read(homeProbePreferencesProvider.future);
    container.read(homeProbeCoordinatorProvider);
    await _pumpIdleTasks(tester);
    expect(fakeRepo.probeCalls, greaterThan(0));
  });
}

Future<void> _pumpIdleTasks(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 10));
  await tester.pump(const Duration(seconds: 1));
}

const List<HomeProbeLibrary> _sampleLibraries = <HomeProbeLibrary>[
  HomeProbeLibrary(
    libraryId: 'lib-a',
    displayName: 'Library A',
    comicCatalog: true,
  ),
];

class _FakeHomePageRepository implements HomePageRepository {
  int probeCalls = 0;

  @override
  Future<LibraryProbeResult> probeLibrary({
    required String libraryId,
    String? password,
  }) async {
    probeCalls++;
    return LibraryProbeResult(
      libraryId: libraryId,
      addedCount: 2,
      changedCount: 1,
      removedCount: 0,
      unreachable: false,
      probedAt: DateTime.now(),
      baselineMissing: false,
    );
  }

  @override
  Stream<List<HomeLibraryAlert>> watchHomeLibraryAlerts() =>
      const Stream<List<HomeLibraryAlert>>.empty();

  @override
  Stream<List<HomeLibraryStat>> watchLibraryStats({required bool excludeR18}) =>
      const Stream<List<HomeLibraryStat>>.empty();
}

class _FakeProbePrefs implements HomeProbePreferencesRepository {
  const _FakeProbePrefs(this._prefs);

  final HomeProbePreferences _prefs;

  @override
  Future<HomeProbePreferences> load() async => _prefs;

  @override
  Future<void> saveHintsEnabled(bool value) async {}
}
