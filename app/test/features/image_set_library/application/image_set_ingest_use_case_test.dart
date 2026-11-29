import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';

class _FakePort implements ImageSetIngestPort {
  final List<bool> retireConfirms = <bool>[];

  @override
  Future<List<ImageSetIngestSession>> listOpenSessions({
    required String libraryId,
  }) async => const <ImageSetIngestSession>[];

  @override
  Future<ImageSetIngestSession> cancel({
    required String libraryId,
    required String sessionId,
  }) => throw UnimplementedError();

  @override
  Future<List<String>> listSourceArchives({required String libraryId}) async =>
      const <String>[];

  @override
  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  }) async => throw UnimplementedError();

  @override
  Future<ImageSetIngestReport> run({
    required String libraryId,
    required String sessionId,
  }) async => throw UnimplementedError();

  @override
  Future<ImageSetIngestSession> complete({
    required String libraryId,
    required String sessionId,
  }) async => throw UnimplementedError();

  @override
  Future<ImageSetIngestSession> retireSource({
    required String libraryId,
    required String sessionId,
    required bool confirm,
  }) async {
    retireConfirms.add(confirm);
    return _session(state: 'completed', sourceRetired: true);
  }
}

ImageSetIngestSession _session({
  required String state,
  bool sourceRetired = false,
}) => ImageSetIngestSession(
  sessionId: 's1',
  libraryId: 'lib',
  sourceRelativePath: 'pics/a.zip',
  targetImageSetId: 'alpha',
  state: state,
  sourceRetired: sourceRetired,
);

void main() {
  test('retireSource is rejected before the session is completed', () {
    final _FakePort port = _FakePort();
    final ImageSetIngestUseCase useCase = ImageSetIngestUseCase(port);

    expect(
      () =>
          useCase.retireSource(_session(state: 'in_progress'), confirmed: true),
      throwsStateError,
    );
    expect(port.retireConfirms, isEmpty);
  });

  test(
    'retireSource forwards confirmation once the session is completed',
    () async {
      final _FakePort port = _FakePort();
      final ImageSetIngestUseCase useCase = ImageSetIngestUseCase(port);

      final ImageSetIngestSession result = await useCase.retireSource(
        _session(state: 'completed'),
        confirmed: true,
      );

      expect(port.retireConfirms, <bool>[true]);
      expect(result.sourceRetired, isTrue);
    },
  );
}
