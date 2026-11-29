import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/manage_trashed_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

void main() {
  test(
    'restore and purge write through port then publish catalog change',
    () async {
      final _FakePort port = _FakePort();
      final _RecordingPublisher events = _RecordingPublisher();
      final ManageTrashedImageSetArtworksUseCase useCase =
          ManageTrashedImageSetArtworksUseCase(port, events);

      await useCase.restoreArtworks(
        libraryId: 'lib-1',
        artworkIds: <String>['w1'],
      );
      await useCase.purgeArtworks(
        libraryId: 'lib-1',
        artworkIds: <String>['w2'],
      );
      await useCase.restorePages(
        libraryId: 'lib-1',
        artworkId: 'w3',
        pageImageIds: <String>['p1'],
      );
      await useCase.purgePages(
        libraryId: 'lib-1',
        artworkId: 'w3',
        pageImageIds: <String>['p2'],
      );

      expect(port.calls, <String>[
        'restoreArtworks:w1',
        'purgeArtworks:w2',
        'restorePage:w3/p1',
        'purgePage:w3/p2',
      ]);
      expect(events.events.length, 4);
      expect(
        events.events.every((DomainEvent e) => e is LibraryCatalogChanged),
        isTrue,
      );
    },
  );

  test('does not publish when purge fails', () async {
    final _RecordingPublisher events = _RecordingPublisher();
    final ManageTrashedImageSetArtworksUseCase useCase =
        ManageTrashedImageSetArtworksUseCase(_FailingPort(), events);

    await expectLater(
      useCase.purgeArtworks(libraryId: 'lib-1', artworkIds: <String>['w1']),
      throwsStateError,
    );
    expect(events.events, isEmpty);
  });
}

class _FakePort implements ImageSetArtworkPort {
  final List<String> calls = <String>[];

  @override
  Future<void> restoreArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async => calls.add('restoreArtworks:${artworkIds.join(',')}');

  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async => calls.add('purgeArtworks:${artworkIds.join(',')}');

  @override
  Future<void> restoreArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async => calls.add('restorePage:$artworkId/${pageImageIds.join(',')}');

  @override
  Future<void> purgeArtworkPages({
    required String libraryId,
    required String artworkId,
    required List<String> pageImageIds,
  }) async => calls.add('purgePage:$artworkId/${pageImageIds.join(',')}');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FailingPort extends _FakePort {
  @override
  Future<void> purgeArtworks({
    required String libraryId,
    required List<String> artworkIds,
  }) async => throw StateError('boom');
}

class _RecordingPublisher implements DomainEventPublisher {
  final List<DomainEvent> events = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => events.add(event);
}
