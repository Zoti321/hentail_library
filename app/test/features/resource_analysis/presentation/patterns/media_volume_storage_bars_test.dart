import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage_bars.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../../support/pump_localized_app.dart';

void main() {
  const library = LibraryStorageSummary(
    libraryId: 'local',
    displayName: 'Local archive',
    resourceTotalSizeKnown: 2500,
    resourceTotalSizeUnknownCount: 2,
  );
  const remote = LibraryStorageSummary(
    libraryId: 'remote',
    displayName: 'Remote archive',
    resourceTotalSizeKnown: 0,
    resourceTotalSizeUnknownCount: 3,
  );

  Future<AppLocalizations> pump(
    WidgetTester tester,
    MediaVolumeStorageBars storage, {
    Size size = const Size(900, 1100),
    double scale = 1,
    Locale locale = const Locale('zh'),
  }) async {
    configureTestView(tester, size);
    await pumpLocalizedApp(
      tester,
      locale: locale,
      home: M3ETheme(
        data: buildAppM3eThemeData(Brightness.light),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: storage,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(
      tester.element(find.byType(MediaVolumeStorageBars)),
    );
  }

  testWidgets(
    'system capacity is independent of library sizes and the global total is not recomputed',
    (tester) async {
      final l10n = await pump(
        tester,
        const MediaVolumeStorageBars(
          resourceTotalSizeKnown: 1234,
          resourceTotalSizeUnknownCount: 9,
          volumes: [
            VolumeStorageBar(
              volumeKey: 'D:',
              totalBytes: 1000,
              availableBytes: 400,
              libraries: [library],
            ),
          ],
          remoteLibraries: [remote],
        ),
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.6,
      );
      expect(find.text(l10n.mediaStorageUsed('600 B')), findsOneWidget);
      expect(find.text(l10n.mediaStorageAvailable('400 B')), findsOneWidget);
      expect(find.text(l10n.mediaStorageTotal('1000 B')), findsOneWidget);
      expect(find.text('1.21 KB'), findsOneWidget);
      expect(find.text(l10n.mediaStorageKnownSize('2.44 KB')), findsOneWidget);
      expect(find.text(l10n.mediaResourceSizeUnknown(9)), findsOneWidget);
      expect(find.text(l10n.mediaResourceSizeUnknown(2)), findsOneWidget);
      expect(find.text(l10n.mediaResourceSizeUnknown(3)), findsOneWidget);
      expect(find.text(l10n.mediaStorageRemoteLibraries), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final available in [0, 1000]) {
    testWidgets(
      'volume capacity preserves ${available == 0 ? 'full' : 'empty'} usage exactly',
      (tester) async {
        await pump(
          tester,
          MediaVolumeStorageBars(
            resourceTotalSizeKnown: 2500,
            volumes: [
              VolumeStorageBar(
                volumeKey: 'D:',
                totalBytes: 1000,
                availableBytes: available,
                libraries: const [library],
              ),
            ],
          ),
        );
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          available == 0 ? 1.0 : 0.0,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final capacity in [
    (total: 0, available: 0),
    (total: -1, available: 0),
    (total: 1000, available: -1),
    (total: 1000, available: 1001),
  ]) {
    testWidgets(
      'invalid capacity keeps library details and offers one retry: $capacity',
      (tester) async {
        var retries = 0;
        final l10n = await pump(
          tester,
          MediaVolumeStorageBars(
            resourceTotalSizeKnown: 2500,
            onRetry: () => retries++,
            volumes: [
              VolumeStorageBar(
                volumeKey: 'D:',
                totalBytes: capacity.total,
                availableBytes: capacity.available,
                libraries: const [library],
              ),
            ],
          ),
        );
        expect(find.byType(LinearProgressIndicator), findsNothing);
        expect(find.text(l10n.mediaStorageCapacityUnavailable), findsOneWidget);
        expect(find.text(library.displayName), findsOneWidget);
        await tester.tap(find.text(l10n.mediaStorageRetry));
        expect(retries, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'remote-only unknown sizes remain visible without a misleading empty state',
    (tester) async {
      final l10n = await pump(
        tester,
        const MediaVolumeStorageBars(
          resourceTotalSizeKnown: 0,
          resourceTotalSizeUnknownCount: 7,
          volumes: [],
          remoteLibraries: [remote],
        ),
      );
      expect(find.text(l10n.mediaStorageRemoteLibraries), findsOneWidget);
      expect(find.text(l10n.mediaStorageKnownSize('0 B')), findsOneWidget);
      expect(find.text(l10n.mediaResourceSizeUnknown(3)), findsOneWidget);
      expect(find.text(l10n.mediaStorageEmpty), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'failed volume queries do not hide libraries or imply an empty library',
    (tester) async {
      final l10n = await pump(
        tester,
        const MediaVolumeStorageBars(
          resourceTotalSizeKnown: 2500,
          volumes: [],
          unavailableLibraries: [library],
        ),
      );
      expect(find.text(l10n.mediaStorageUnavailable), findsOneWidget);
      expect(find.text(l10n.mediaStorageEmpty), findsNothing);
      expect(find.text(l10n.mediaStorageKnownSize('2.44 KB')), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.widgetWithText(TextButton, l10n.mediaStorageRetry),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'no libraries has an empty state while a known zero-byte resource remains a detail row',
    (tester) async {
      var l10n = await pump(
        tester,
        const MediaVolumeStorageBars(resourceTotalSizeKnown: 0, volumes: []),
      );
      expect(find.text(l10n.mediaStorageEmpty), findsOneWidget);
      await pump(
        tester,
        const MediaVolumeStorageBars(
          resourceTotalSizeKnown: 0,
          volumes: [],
          remoteLibraries: [
            LibraryStorageSummary(
              libraryId: 'zero',
              displayName: 'Zero byte resource',
              resourceTotalSizeKnown: 0,
            ),
          ],
        ),
      );
      expect(find.text('Zero byte resource'), findsOneWidget);
      expect(find.text(l10n.mediaStorageEmpty), findsNothing);
      expect(find.text(l10n.mediaResourceSizeUnknown(0)), findsNothing);
    },
  );

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'many libraries and long labels wrap in compact layout: $locale, $scale',
        (tester) async {
          final libraries = [
            for (var i = 0; i < 8; i++)
              LibraryStorageSummary(
                libraryId: '$i',
                displayName:
                    'A very long library name with complete collected editions number $i',
                resourceTotalSizeKnown: i * 1024,
                resourceTotalSizeUnknownCount: i,
              ),
          ];
          await pump(
            tester,
            MediaVolumeStorageBars(
              resourceTotalSizeKnown: 999,
              volumes: [
                VolumeStorageBar(
                  volumeKey: 'A long volume name for an external archive disk',
                  totalBytes: 100000,
                  availableBytes: 10000,
                  libraries: libraries,
                ),
              ],
            ),
            size: const Size(390, 844),
            scale: scale,
            locale: locale,
          );
          await tester.scrollUntilVisible(
            find.text(libraries.last.displayName),
            400,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            tester.getTopLeft(find.text(libraries.first.displayName)).dy,
            lessThan(
              tester.getTopLeft(find.text(libraries.last.displayName)).dy,
            ),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
