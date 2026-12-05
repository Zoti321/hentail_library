import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/library_collections_page.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_app.dart';
import '../fake_comic_collection_repository.dart';

void main() {
  testWidgets('library collections empty state', (WidgetTester tester) async {
    await pumpApp(
      tester,
      overrides: <Override>[
        ...domainEventBusOverrides(),
        comicCollectionRepositoryProvider.overrideWithValue(
          FakeComicCollectionRepository(),
        ),
      ],
      home: const LibraryCollectionsPage(libraryId: 'lib'),
    );
    await tester.pumpAndSettle();
    expect(find.text('本库尚无合集。'), findsOneWidget);
  });
}
