import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_ingest_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_ingest_sheet.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:riverpod/misc.dart' show Override;

import '../preview/md3e_image_set_browse_preview_data.dart';

enum ImageSetIngestLabScenario { inProgress, completed, blockedByTrash }

/// Lab / Widgetbook：压缩包导入流程的运行中 / 已完成 / 被回收站占用报告。无 FRB。
class ImageSetIngestSheetLabHost extends StatelessWidget {
  const ImageSetIngestSheetLabHost({
    super.key,
    this.scenario = ImageSetIngestLabScenario.inProgress,
  });

  final ImageSetIngestLabScenario scenario;

  static const ImageSetIngestSession _session = ImageSetIngestSession(
    sessionId: 'lab-ingest',
    libraryId: Md3eImageSetBrowsePreviewData.libraryId,
    sourceRelativePath: 'alpha/pack.zip',
    targetImageSetId: 'alpha',
    state: 'in_progress',
    sourceRetired: false,
  );

  static const ImageSetIngestSession _completed = ImageSetIngestSession(
    sessionId: 'lab-ingest',
    libraryId: Md3eImageSetBrowsePreviewData.libraryId,
    sourceRelativePath: 'alpha/pack.zip',
    targetImageSetId: 'alpha',
    state: 'completed',
    sourceRetired: false,
  );

  static const ImageSetIngestReport _completedReport = ImageSetIngestReport(
    sessionId: 'lab-ingest',
    lines: <ImageSetIngestReportLine>[
      ImageSetIngestReportLine(name: 'a.jpg', outcome: 'extracted'),
      ImageSetIngestReportLine(name: 'dup.jpg', outcome: 'skipped_collision'),
      ImageSetIngestReportLine(name: 'notes.txt', outcome: 'skipped_non_image'),
    ],
  );

  static const ImageSetIngestReport _blockedReport = ImageSetIngestReport(
    sessionId: 'lab-ingest',
    lines: <ImageSetIngestReportLine>[
      ImageSetIngestReportLine(name: 'a.jpg', outcome: 'extracted'),
      ImageSetIngestReportLine(
        name: 'trashed.jpg',
        outcome: 'blocked_by_trash',
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final ImageSetIngestSession session = switch (scenario) {
      ImageSetIngestLabScenario.completed => _completed,
      ImageSetIngestLabScenario.inProgress ||
      ImageSetIngestLabScenario.blockedByTrash => _session,
    };
    final ImageSetIngestReport? report = switch (scenario) {
      ImageSetIngestLabScenario.inProgress => null,
      ImageSetIngestLabScenario.completed => _completedReport,
      ImageSetIngestLabScenario.blockedByTrash => _blockedReport,
    };
    return ProviderScope(
      overrides: _overrides,
      child: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: ImageSetIngestSheet(
            libraryId: Md3eImageSetBrowsePreviewData.libraryId,
            initialSession: session,
            initialReport: report,
            initialRunning: scenario == ImageSetIngestLabScenario.inProgress,
          ),
        ),
      ),
    );
  }
}

class _LabNoopEvents implements DomainEventPublisher {
  const _LabNoopEvents();

  @override
  void publish(DomainEvent event) {}
}

List<Override> get _overrides => <Override>[
  imageSetIngestPortProvider.overrideWithValue(const _LabIngestPort()),
  imageSetIngestUseCaseProvider.overrideWithValue(
    const ImageSetIngestUseCase(_LabIngestPort(), _LabNoopEvents()),
  ),
  imageSetLibraryGatesQueryProvider.overrideWithValue(
    (String libraryId) async =>
        const ImageSetLibraryGates(resourceMutation: true),
  ),
  imageSetListQueryProvider.overrideWithValue(
    (String libraryId) async => const <ImageSet>[
      Md3eImageSetBrowsePreviewData.alpha,
    ],
  ),
];

class _LabIngestPort implements ImageSetIngestPort {
  const _LabIngestPort();

  static const ImageSetIngestSession _idle = ImageSetIngestSession(
    sessionId: 'lab-ingest',
    libraryId: Md3eImageSetBrowsePreviewData.libraryId,
    sourceRelativePath: 'alpha/pack.zip',
    targetImageSetId: 'alpha',
    state: 'in_progress',
    sourceRetired: false,
  );

  @override
  Future<List<String>> listSourceArchives({required String libraryId}) async =>
      const <String>['root.zip', 'alpha/pack.zip'];

  @override
  Future<List<ImageSetIngestSession>> listOpenSessions({
    required String libraryId,
  }) async => const <ImageSetIngestSession>[];

  @override
  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  }) async => _idle;

  @override
  Future<ImageSetIngestReport> run({
    required String libraryId,
    required String sessionId,
  }) async => ImageSetIngestSheetLabHost._completedReport;

  @override
  Future<ImageSetIngestSession> complete({
    required String libraryId,
    required String sessionId,
  }) async => ImageSetIngestSheetLabHost._completed;

  @override
  Future<ImageSetIngestSession> retireSource({
    required String libraryId,
    required String sessionId,
    required bool confirm,
  }) async => ImageSetIngestSheetLabHost._completed;

  @override
  Future<ImageSetIngestSession> cancel({
    required String libraryId,
    required String sessionId,
  }) async => _idle;
}
