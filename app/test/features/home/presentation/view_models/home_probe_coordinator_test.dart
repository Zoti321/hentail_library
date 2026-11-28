import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/app_settings/presentation/view_models/settings_notifier.dart';
import 'package:hentai_library/features/home/domain/home_library_stat.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/domain/home_page_repository.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_providers.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_visibility_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_probe_coordinator_notifier.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/library_admin/domain/local_library.dart';
import 'package:hentai_library/features/library_admin/domain/resource_format_category.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/libraries_notifier.dart';
import 'package:hentai_library/features/library_admin/presentation/view_models/scan_library_controller.dart';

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
        settingsProvider.overrideWith(() => _Settings(AppSetting())),
        librariesProvider.overrideWith(
          () => _LibrariesNotifier(_sampleLibraries),
        ),
        scanLibraryControllerProvider.overrideWith(_IdleScan.new),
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
        settingsProvider.overrideWith(
          () => _Settings(
            AppSetting(libraryResourceProbeHintsEnabled: true),
          ),
        ),
        librariesProvider.overrideWith(
          () => _LibrariesNotifier(_sampleLibraries),
        ),
        scanLibraryControllerProvider.overrideWith(_IdleScan.new),
      ],
    );
    addTearDown(container.dispose);
    container.read(homePageVisibleProvider.notifier).setVisible(true);
    await container.read(librariesProvider.future);
    await container.read(settingsProvider.future);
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

const List<LocalLibrary> _sampleLibraries = <LocalLibrary>[
  (
    libraryId: 'lib-a',
    kind: 'local',
    catalogKind: 'comic',
    rootPath: '/tmp/a',
    name: 'Library A',
    enabledResourceFormatCategories: <ResourceFormatCategory>[
      ResourceFormatCategory.archive,
    ],
    username: '',
    allowHttp: false,
    scanOnStartup: false,
    scanInterval: ScanInterval.disabled,
    pinned: false,
    sidebarOrder: 0,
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

class _Settings extends SettingsNotifier {
  _Settings(this._setting);

  final AppSetting _setting;

  @override
  Future<AppSetting> build() async => _setting;
}

class _LibrariesNotifier extends LibrariesNotifier {
  _LibrariesNotifier(this._libraries);

  final List<LocalLibrary> _libraries;

  @override
  Future<LibrariesState> build() async =>
      LibrariesState(libraries: _libraries);
}

class _IdleScan extends ScanLibraryController {
  @override
  ScanLibraryState build() => const ScanLibraryState();
}