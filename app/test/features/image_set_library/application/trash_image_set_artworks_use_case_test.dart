import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/trash_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

void main() {
  test('trashes via port then publishes LibraryCatalogChanged', () async {
    final _FakePort port = _FakePort();
    final _RecordingPublisher events = _RecordingPublisher();
    final TrashImageSetArtworksUseCase useCase = TrashImageSetArtworksUseCase(
      port,
      events,
    );

    await useCase(libraryId: 'lib-1', artworkIds: <String>['w1', 'w2']);

    expect(port.trashed, <String>['lib-1:w1,w2']);
    expect(events.events.single, isA<LibraryCatalogChanged>());
  });

  test('does not publish when port fails', () async {
    final _RecordingPublisher events = _RecordingPublisher();
    final TrashImageSetArtworksUseCase useCase = TrashImageSetArtworksUseCase(
      _FailingPort(),
      events,
    );

    await expectLater(
      useCase(libraryId: 'lib-1', artworkIds: <String>['w1']),
      throwsStateError,
    );
    expect(events.events, isEmpty);
  });
}

class _FakePort implements ImageSetArtworkPort {
  final List<String> trashed = <String>[];

  @override
  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async => trashed.add('$libraryId:${artworkIds.join(',')}');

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
  }) async => ImageSetArtworkFacets.empty;

  @override
  Future<void> updateArtworkTitle({
    required String libraryId,
    required String artworkId,
    required String title,
  }) async {}

  @override
  Future<void> updateArtworkLinks({
    required String libraryId,
    required String artworkId,
    required List<String> urls,
  }) async {}

  @override
  Future<void> updateArtworkFacets({
    required String libraryId,
    required String artworkId,
    required ImageSetArtworkFacets facets,
  }) async {}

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
}

class _FailingPort extends _FakePort {
  @override
  Future<void> trashArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async => throw StateError('boom');
}

class _RecordingPublisher implements DomainEventPublisher {
  final List<DomainEvent> events = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => events.add(event);
}
