import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';

/// Ingest session lifecycle (ADR-0079 §19–20). Source deletion only after the session is `completed`.
class ImageSetIngestUseCase {
  const ImageSetIngestUseCase(this._port);

  final ImageSetIngestPort _port;

  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  }) => _port.start(
    libraryId: libraryId,
    sourceRelativePath: sourceRelativePath,
    targetImageSetId: targetImageSetId,
  );

  Future<ImageSetIngestReport> run(ImageSetIngestSession session) =>
      _port.run(libraryId: session.libraryId, sessionId: session.sessionId);

  Future<ImageSetIngestSession> complete(ImageSetIngestSession session) => _port
      .complete(libraryId: session.libraryId, sessionId: session.sessionId);

  Future<List<ImageSetIngestSession>> listOpenSessions(String libraryId) =>
      _port.listOpenSessions(libraryId: libraryId);

  Future<ImageSetIngestSession> cancel(ImageSetIngestSession session) =>
      _port.cancel(libraryId: session.libraryId, sessionId: session.sessionId);

  Future<ImageSetIngestSession> retireSource(
    ImageSetIngestSession session, {
    required bool confirmed,
  }) {
    if (!session.isCompleted) {
      throw StateError('ingest source can only be retired after completion');
    }
    return _port.retireSource(
      libraryId: session.libraryId,
      sessionId: session.sessionId,
      confirm: confirmed,
    );
  }
}
