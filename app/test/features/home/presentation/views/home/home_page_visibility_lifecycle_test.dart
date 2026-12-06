import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/home/presentation/providers/home_page_visibility_provider.dart';
import 'package:hentai_library/features/home/presentation/view_models/home_page_dashboard_notifier.dart';
import 'package:hentai_library/features/home/presentation/views/home/home_page.dart';
import 'package:hentai_library/features/reading_stats/public.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../../support/pump_localized_app.dart';

const HomePageCounts _emptyCounts = HomePageCounts(
  comicCount: 0,
  tagCount: 0,
  seriesCount: 0,
  authorCount: 0,
  parodyCount: 0,
  characterCount: 0,
  libraryCount: 0,
);

List<Override> get _homeOverrides => <Override>[
  homePageCountsStreamProvider.overrideWith(
    (ref) => Stream<HomePageCounts>.value(_emptyCounts),
  ),
  readingActivityStatsStreamProvider.overrideWith(
    (ref) => Stream<ReadingActivityStats>.value(ReadingActivityStats.empty),
  ),
];

void main() {
  testWidgets(
    'leaving HomePage clears visibility without using disposed WidgetRef',
    (WidgetTester tester) async {
      final ProviderContainer container = ProviderContainer(
        overrides: _homeOverrides,
      );
      addTearDown(container.dispose);

      Widget shell(Widget home) => UncontrolledProviderScope(
        container: container,
        child: buildLocalizedTestMaterialApp(home: home),
      );

      await tester.pumpWidget(
        shell(const HomePage(libraryManagementSection: SizedBox.shrink())),
      );
      await tester.pump(); // post-frame → setVisible(true)

      expect(container.read(homePageVisibleProvider), isTrue);
      expect(
        tester.widget<HomeLayout>(find.byType(HomeLayout)).onOpenCollections,
        isNull,
      );

      // Home → library route unmounts HomePage while the shell ProviderScope lives.
      await tester.pumpWidget(shell(const SizedBox.shrink()));
      await tester.pump(); // flush dispose microtask → setVisible(false)

      expect(tester.takeException(), isNull);
      expect(container.read(homePageVisibleProvider), isFalse);
    },
  );
}
