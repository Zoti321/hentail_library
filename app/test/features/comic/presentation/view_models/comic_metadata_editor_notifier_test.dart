import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/comic/public/comic_metadata_types.dart';
import 'package:hentai_library/composition/overrides/domain_event_bus_overrides.dart';
import 'package:hentai_library/composition/feature_state_overrides.dart';
import 'package:hentai_library/composition/composition_overrides.dart';
import 'package:hentai_library/features/comic/domain/comic.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/features/comic/domain/value_objects/comic_metadata_form.dart';
import 'package:hentai_library/shared/domain/models/value_objects/series_item_membership.dart';
import 'package:hentai_library/features/comic/domain/repositories/comic_user_metadata_repository.dart';
import 'package:hentai_library/features/comic/presentation/providers/comic_repository_providers.dart';
import 'package:hentai_library/features/series/domain/series_repository.dart';
import 'package:hentai_library/features/comic/application/apply_comic_metadata_form_use_case.dart';
import 'package:hentai_library/features/comic/presentation/view_models/comic_metadata_editor_notifier.dart';
import 'package:hentai_library/features/series/public/providers/series_repository_providers.dart';
import 'package:hentai_library/features/bootstrap/presentation/view_models/aggregates.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

class _RecordingComicRepository implements ComicUserMetadataRepository {
  final List<String> updatedTitles = <String>[];
  final List<({String comicId, bool? title})> lockCalls =
      <({String comicId, bool? title})>[];

  @override
  Future<void> updateUserMeta(
    String comicId, {
    String? title,
    String? description,
    bool clearDescription = false,
    DateTime? publishedAt,
    bool clearPublishedAt = false,
    List<String>? authors,
    ContentRating? contentRating,
    List<Tag>? tags,
    List<String>? languages,
    List<String>? parodies,
    List<String>? characters,
  }) async {
    updatedTitles.add(title ?? '');
  }

  @override
  Future<void> setMetaLocks(
    String comicId, {
    bool? title,
    bool? description,
    bool? publishedAt,
    bool? contentRating,
    bool? authors,
    bool? tags,
    bool? languages,
    bool? parodies,
    bool? characters,
  }) async {
    lockCalls.add((comicId: comicId, title: title));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingSeriesRepository implements SeriesRepository {
  SeriesItemMembership? membership;
  final List<double> writtenSortOrders = <double>[];

  @override
  Future<SeriesItemMembership?> findMembershipByComicId(String comicId) async =>
      membership;

  @override
  Future<void> updateSeriesItemSortOrder({
    required String seriesId,
    required String comicId,
    required double sortOrder,
  }) async {
    writtenSortOrders.add(sortOrder);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Comic _comic() {
  final DateTime now = DateTime.utc(2024, 1, 1);
  return Comic.restore(
    comicId: 'comic-1',
    path: '/library/comic-1',
    resourceType: ResourceType.dir,
    resourceSize: 0,
    createdAt: now,
    lastUpdatedAt: now,
    title: '原标题',
    contentRating: ContentRating.safe,
    authors: const [],
    tags: const [],
    languages: const [],
    parodies: const [],
    characters: const [],
    pageCount: 1,
  );
}

const SeriesItemMembership _membership = (
  seriesId: 'series-1',
  sortOrder: 1,
  sortOrderLocked: false,
);

void main() {
  late _RecordingComicRepository comicRepo;
  late _RecordingSeriesRepository seriesRepo;
  late ProviderContainer container;

  setUp(() {
    comicRepo = _RecordingComicRepository();
    seriesRepo = _RecordingSeriesRepository();
    container = ProviderContainer(
      overrides: <Override>[
        ...domainEventBusOverrides(),
        ...featureStateOverrides(),
        ...bootstrapCompositionOverrides(),
        comicUserMetadataRepositoryProvider.overrideWithValue(comicRepo),
        seriesRepoProvider.overrideWithValue(seriesRepo),
      ],
    );
  });

  tearDown(() => container.dispose());

  ComicMetadataEditorNotifier editor() =>
      container.read(comicMetadataEditorProvider.notifier);

  int revision() => container.read(libraryRevisionProvider).revision;

  test('apply persists the form and bumps library revision', () async {
    final Comic original = _comic();
    final int before = revision();

    final ComicMetadataApplyResult result = await editor().apply(
      ComicMetadataForm.fromComic(original).copyWith(title: '新标题'),
      original,
    );

    expect(result, isA<ComicMetadataApplySucceeded>());
    expect(comicRepo.updatedTitles, <String>['新标题']);
    expect(revision(), greaterThan(before));
  });

  test('setLocks forwards the lock patch to the repository', () async {
    await editor().setLocks('comic-1', title: true);

    expect(comicRepo.lockCalls, <({String comicId, bool? title})>[
      (comicId: 'comic-1', title: true),
    ]);
  });

  test(
    'findSeriesMembership reads membership from series repository',
    () async {
      seriesRepo.membership = _membership;

      expect(await editor().findSeriesMembership('comic-1'), _membership);
    },
  );

  test('persistSeriesSort writes a changed order and bumps revision', () async {
    final int before = revision();

    await editor().persistSeriesSort(
      comicId: 'comic-1',
      seed: _membership,
      sortOrder: 2,
      draftLocked: false,
    );

    expect(seriesRepo.writtenSortOrders, <double>[2]);
    expect(revision(), greaterThan(before));
  });

  test('persistSeriesSort leaves revision untouched when unchanged', () async {
    final int before = revision();

    await editor().persistSeriesSort(
      comicId: 'comic-1',
      seed: _membership,
      sortOrder: 1,
      draftLocked: false,
    );

    expect(seriesRepo.writtenSortOrders, isEmpty);
    expect(revision(), before);
  });
}
