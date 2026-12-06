import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/merge_image_set_artworks_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_artwork.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

void main() {
  test('merges via port then publishes LibraryCatalogChanged', () async {
    final _FakePort port = _FakePort();
    final _RecordingPublisher events = _RecordingPublisher();
    final MergeImageSetArtworksUseCase useCase = MergeImageSetArtworksUseCase(
      port,
      events,
    );

    await useCase(
      libraryId: 'lib-1',
      targetArtworkId: 'w1',
      sourceArtworkIds: <String>['w2', 'w3'],
    );

    expect(port.merged, <String>['lib-1:w1<-w2,w3']);
    expect(events.events.single, isA<LibraryCatalogChanged>());
  });

  test('does not publish when port fails', () async {
    final _RecordingPublisher events = _RecordingPublisher();
    final MergeImageSetArtworksUseCase useCase = MergeImageSetArtworksUseCase(
      _FailingPort(),
      events,
    );

    await expectLater(
      useCase(
        libraryId: 'lib-1',
        targetArtworkId: 'w1',
        sourceArtworkIds: <String>['w2'],
      ),
      throwsStateError,
    );
    expect(events.events, isEmpty);
  });
}

class _FakePort implements ImageSetArtworkPort {
  final List<String> merged = <String>[];

  @override
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async =>
      merged.add('$libraryId:$targetArtworkId<-${sourceArtworkIds.join(',')}');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FailingPort extends _FakePort {
  @override
  Future<void> mergeArtworks({
    required String libraryId,
    required String targetArtworkId,
    required List<String> sourceArtworkIds,
  }) async => throw StateError('boom');
}

class _RecordingPublisher implements DomainEventPublisher {
  final List<DomainEvent> events = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => events.add(event);
}
