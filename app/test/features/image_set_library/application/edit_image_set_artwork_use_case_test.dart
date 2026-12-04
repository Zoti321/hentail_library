import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork_metadata_form.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

void main() {
  test(
    'accepted Artwork facets and links are isolated from mutable draft lists',
    () async {
      final port = _PendingTitlePort();
      final events = _Events();
      final useCase = EditImageSetArtworkUseCase(port, events);
      final tags = <String>['accepted tag'];
      final parodies = <String>['accepted parody'];
      final characters = <String>['accepted character'];
      final links = <String>['https://accepted.example'];
      final pending = useCase.applyMetadataForm(
        libraryId: 'l',
        original: const ImageSetArtwork(
          artworkId: 'w',
          title: 'original',
          pageImageIds: ['p1'],
        ),
        currentFacets: ImageSetArtworkFacets.empty,
        form: ImageSetArtworkMetadataForm(
          title: 'accepted title',
          links: links,
          facets: ImageSetArtworkFacets(
            tags: tags,
            parodies: parodies,
            characters: characters,
          ),
        ),
      );
      expect(port.calls, ['title:accepted title']);
      tags[0] = 'later tag';
      parodies[0] = 'later parody';
      characters[0] = 'later character';
      links[0] = 'https://later.example';
      port.titleDone.complete();
      await pending;

      expect(port.savedFacets!.tags, ['accepted tag']);
      expect(port.savedFacets!.parodies, ['accepted parody']);
      expect(port.savedFacets!.characters, ['accepted character']);
      expect(port.calls, [
        'title:accepted title',
        'links:https://accepted.example',
        'facets:accepted tag',
      ]);
      expect(events.events, hasLength(3));
    },
  );

  test(
    'each Artwork write forwards to port and publishes LibraryCatalogChanged',
    () async {
      final _Port port = _Port();
      final _Events events = _Events();
      final EditImageSetArtworkUseCase useCase = EditImageSetArtworkUseCase(
        port,
        events,
      );

      await useCase.updateTitle(libraryId: 'l', artworkId: 'w', title: 'T');
      await useCase.updateLinks(
        libraryId: 'l',
        artworkId: 'w',
        urls: <String>['https://a.com'],
      );
      await useCase.updateFacets(
        libraryId: 'l',
        artworkId: 'w',
        facets: const ImageSetArtworkFacets(tags: <String>['x']),
      );

      expect(port.calls, <String>[
        'title:T',
        'links:https://a.com',
        'facets:x',
      ]);
      expect(events.events, hasLength(3));
      expect(
        events.events.every((DomainEvent e) => e is LibraryCatalogChanged),
        isTrue,
      );
    },
  );

  test('failed write does not publish', () async {
    final _Events events = _Events();
    final EditImageSetArtworkUseCase useCase = EditImageSetArtworkUseCase(
      _FailingPort(),
      events,
    );

    await expectLater(
      useCase.updateTitle(libraryId: 'l', artworkId: 'w', title: 'T'),
      throwsStateError,
    );
    expect(events.events, isEmpty);
  });

  test(
    'applyMetadataForm writes only changed fields from entity diff',
    () async {
      final _Port port = _Port();
      final _Events events = _Events();
      final EditImageSetArtworkUseCase useCase = EditImageSetArtworkUseCase(
        port,
        events,
      );
      const ImageSetArtwork original = ImageSetArtwork(
        artworkId: 'w',
        title: '旧',
        pageImageIds: <String>['p1'],
        links: <String>['https://a.example'],
      );
      const ImageSetArtworkFacets facets = ImageSetArtworkFacets(
        tags: <String>['t'],
      );

      final ImageSetArtworkMetadataApplyResult unchanged = await useCase
          .applyMetadataForm(
            libraryId: 'l',
            original: original,
            currentFacets: facets,
            form: ImageSetArtworkMetadataForm.fromArtwork(original, facets),
          );
      expect(unchanged, isA<ImageSetArtworkMetadataApplySucceeded>());
      expect(
        (unchanged as ImageSetArtworkMetadataApplySucceeded).persisted,
        isFalse,
      );
      expect(port.calls, isEmpty);

      final ImageSetArtworkMetadataApplyResult changed = await useCase
          .applyMetadataForm(
            libraryId: 'l',
            original: original,
            currentFacets: facets,
            form: ImageSetArtworkMetadataForm(
              title: '新',
              links: const <String>['https://a.example'],
              facets: facets,
            ),
          );
      expect(changed, isA<ImageSetArtworkMetadataApplySucceeded>());
      expect(port.calls, <String>['title:新']);
      expect(events.events, hasLength(1));
    },
  );
}

class _Port implements ImageSetArtworkPort {
  final List<String> calls = <String>[];

  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async => calls.add('title:$title');

  @override
  Future<void> updateArtworkLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  }) async => calls.add('links:${urls.join(',')}');

  @override
  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) async => calls.add('facets:${facets.tags.join(',')}');

  @override
  Future<List<ImageSetArtwork>> listArtworks({
    required String libraryId,
    required String imageSetId,
  }) => throw UnimplementedError();

  @override
  Future<int> countTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) => throw UnimplementedError();

  @override
  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) => throw UnimplementedError();

  @override
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async {}

  @override
  Future<String> splitArtwork({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async => 'split-$artworkId';

  @override
  Future<void> moveArtworkPages({
    required String libraryId,
    required String fromArtworkId,
    required String toArtworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<List<TrashedArtworkEntry>> listTrashedArtworks({
    required String libraryId,
    required String imageSetId,
  }) async => const <TrashedArtworkEntry>[];

  @override
  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async {}

  @override
  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async {}

  @override
  Future<ImageSetArtworkFacets> getArtworkFacets({
    required String libraryId,
    required String artworkId,
  }) => throw UnimplementedError();
}

class _PendingTitlePort extends _Port {
  final titleDone = Completer<void>();
  ImageSetArtworkFacets? savedFacets;

  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async {
    await super.updateArtworkTitle(
      libraryId: libraryId,
      artworkId: artworkId,
      title: title,
    );
    await titleDone.future;
  }

  @override
  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) async {
    savedFacets = facets;
    await super.updateArtworkFacets(
      libraryId: libraryId,
      artworkId: artworkId,
      facets: facets,
    );
  }
}

class _FailingPort extends _Port {
  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async => throw StateError('boom');
}

class _Events implements DomainEventPublisher {
  final List<DomainEvent> events = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => events.add(event);
}
