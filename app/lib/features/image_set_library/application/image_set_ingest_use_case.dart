import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

/// Ingest session lifecycle (ADR-0079 §19–20). Source deletion only after the session is `completed`.
/// Catalog / disk writes publish [LibraryCatalogChanged] after success (Core does not).
class ImageSetIngestUseCase {
  const ImageSetIngestUseCase(this._port, this._events);

  final ImageSetIngestPort _port;
  final DomainEventPublisher _events;

  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  }) => _port.start(
    libraryId: libraryId,
    sourceRelativePath: sourceRelativePath,
    targetImageSetId: targetImageSetId,
  );

  Future<ImageSetIngestReport> run(ImageSetIngestSession session) async {
    final ImageSetIngestReport report = await _port.run(
      libraryId: session.libraryId,
      sessionId: session.sessionId,
    );
    _events.publish(const LibraryCatalogChanged());
    return report;
  }

  Future<ImageSetIngestSession> complete(ImageSetIngestSession session) => _port
      .complete(libraryId: session.libraryId, sessionId: session.sessionId);

  Future<List<ImageSetIngestSession>> listOpenSessions(String libraryId) =>
      _port.listOpenSessions(libraryId: libraryId);

  Future<ImageSetIngestSession> cancel(ImageSetIngestSession session) =>
      _port.cancel(libraryId: session.libraryId, sessionId: session.sessionId);

  Future<ImageSetIngestSession> retireSource(
    ImageSetIngestSession session, {
    required bool confirmed,
  }) async {
    if (!session.isCompleted) {
      throw StateError('ingest source can only be retired after completion');
    }
    final ImageSetIngestSession result = await _port.retireSource(
      libraryId: session.libraryId,
      sessionId: session.sessionId,
      confirm: confirmed,
    );
    _events.publish(const LibraryCatalogChanged());
    return result;
  }
}
