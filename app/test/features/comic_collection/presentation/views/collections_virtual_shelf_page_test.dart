import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/features/comic_collection/presentation/views/collections_virtual_shelf_page.dart';
import 'package:hentai_library/features/library_admin/domain/libraries_state.dart';
import 'package:hentai_library/features/library_admin/domain/value_objects/scan_interval.dart';
import 'package:hentai_library/features/library_admin/public.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_app.dart';
import '../fake_comic_collection_repository.dart';

void main() {
  testWidgets('virtual shelf shows read-only banner', (WidgetTester tester) async {
    await pumpApp(
      tester,
      overrides: <Override>[
        ...domainEventBusOverrides(),
        librariesStateProvider.overrideWithValue(
          const AsyncData<LibrariesState>(
            LibrariesState(
              libraries: <LocalLibrary>[
                (
                  libraryId: 'lib',
                  kind: 'local',
                  catalogKind: 'comic',
                  rootPath: '/c',
                  name: 'Comics',
                  enabledResourceFormatCategories: [],
                  username: '',
                  allowHttp: false,
                  scanOnStartup: false,
                  scanInterval: ScanInterval.disabled,
                  pinned: false,
                  sidebarOrder: 0,
                ),
              ],
            ),
          ),
        ),
        comicCollectionRepositoryProvider.overrideWithValue(
          FakeComicCollectionRepository(
            seed: <String, List<ComicUserCollection>>{
              'lib': <ComicUserCollection>[
                const ComicUserCollection(
                  collectionId: 'c1',
                  libraryId: 'lib',
                  name: 'Shelf',
                  memberComicIds: <String>['x'],
                ),
              ],
            },
          ),
        ),
      ],
      home: const CollectionsVirtualShelfPage(),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('跨漫画库只读汇总'), findsOneWidget);
  });
}