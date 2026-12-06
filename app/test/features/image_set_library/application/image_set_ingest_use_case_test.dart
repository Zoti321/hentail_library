import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/shared/domain/events/events.dart';

class _FakePort implements ImageSetIngestPort {
  final List<bool> retireConfirms = <bool>[];
  bool runFails = false;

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
  }) async {
    if (runFails) {
      throw StateError('run failed');
    }
    return const ImageSetIngestReport(
      sessionId: 's1',
      lines: <ImageSetIngestReportLine>[
        ImageSetIngestReportLine(name: 'a.jpg', outcome: 'extracted'),
      ],
    );
  }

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

class _RecordingPublisher implements DomainEventPublisher {
  final List<DomainEvent> events = <DomainEvent>[];

  @override
  void publish(DomainEvent event) => events.add(event);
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
    final _RecordingPublisher events = _RecordingPublisher();
    final ImageSetIngestUseCase useCase = ImageSetIngestUseCase(port, events);

    expect(
      () =>
          useCase.retireSource(_session(state: 'in_progress'), confirmed: true),
      throwsStateError,
    );
    expect(port.retireConfirms, isEmpty);
    expect(events.events, isEmpty);
  });

  test(
    'retireSource forwards confirmation and publishes catalog change',
    () async {
      final _FakePort port = _FakePort();
      final _RecordingPublisher events = _RecordingPublisher();
      final ImageSetIngestUseCase useCase = ImageSetIngestUseCase(port, events);

      final ImageSetIngestSession result = await useCase.retireSource(
        _session(state: 'completed'),
        confirmed: true,
      );

      expect(port.retireConfirms, <bool>[true]);
      expect(result.sourceRetired, isTrue);
      expect(events.events, <DomainEvent>[const LibraryCatalogChanged()]);
    },
  );

  test('run publishes catalog change after success', () async {
    final _FakePort port = _FakePort();
    final _RecordingPublisher events = _RecordingPublisher();
    final ImageSetIngestUseCase useCase = ImageSetIngestUseCase(port, events);

    final ImageSetIngestReport report = await useCase.run(
      _session(state: 'in_progress'),
    );

    expect(report.lines, isNotEmpty);
    expect(events.events, <DomainEvent>[const LibraryCatalogChanged()]);
  });

  test('run does not publish when the port fails', () async {
    final _FakePort port = _FakePort()..runFails = true;
    final _RecordingPublisher events = _RecordingPublisher();
    final ImageSetIngestUseCase useCase = ImageSetIngestUseCase(port, events);

    await expectLater(
      useCase.run(_session(state: 'in_progress')),
      throwsStateError,
    );
    expect(events.events, isEmpty);
  });
}
