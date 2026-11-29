import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/application/image_set_ingest_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_ingest_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_ingest_sheet.dart';
import 'package:hentai_library/shared/application/errors/app_exception.dart';
import 'package:hentai_library/shared/domain/events/events.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

class _FakeIngestPort implements ImageSetIngestPort {
  _FakeIngestPort({
    this.startError,
    this.open = const <ImageSetIngestSession>[],
    this.holdRun = false,
    this.archives = const <String>['pics/a.zip'],
    this.reportLines = const <ImageSetIngestReportLine>[
      ImageSetIngestReportLine(name: 'a.jpg', outcome: 'extracted'),
      ImageSetIngestReportLine(name: 'notes.txt', outcome: 'skipped_non_image'),
    ],
  });

  final Object? startError;
  final List<ImageSetIngestSession> open;
  final bool holdRun;
  final List<String> archives;
  final List<ImageSetIngestReportLine> reportLines;
  final Completer<void> _cancelSignal = Completer<void>();
  bool _completed = false;
  bool _retired = false;

  @override
  Future<List<ImageSetIngestSession>> listOpenSessions({
    required String libraryId,
  }) async => open;

  @override
  Future<ImageSetIngestSession> cancel({
    required String libraryId,
    required String sessionId,
  }) async => _current;

  /// Test hook: the running member finishes and the run stops at the boundary.
  void reachBoundary() {
    if (!_cancelSignal.isCompleted) {
      _cancelSignal.complete();
    }
  }

  @override
  Future<List<String>> listSourceArchives({required String libraryId}) async =>
      archives;

  ImageSetIngestSession get _current => ImageSetIngestSession(
    sessionId: 's1',
    libraryId: 'lib',
    sourceRelativePath: 'pics/a.zip',
    targetImageSetId: 'alpha-id',
    state: _completed ? 'completed' : 'in_progress',
    sourceRetired: _retired,
  );

  @override
  Future<ImageSetIngestSession> start({
    required String libraryId,
    required String sourceRelativePath,
    required String targetImageSetId,
  }) async {
    if (startError != null) {
      throw startError!;
    }
    return _current;
  }

  @override
  Future<ImageSetIngestReport> run({
    required String libraryId,
    required String sessionId,
  }) async {
    if (holdRun) {
      await _cancelSignal.future;
      return const ImageSetIngestReport(
        sessionId: 's1',
        lines: <ImageSetIngestReportLine>[
          ImageSetIngestReportLine(name: 'a.jpg', outcome: 'extracted'),
          ImageSetIngestReportLine(name: 'b.jpg', outcome: 'cancelled'),
        ],
      );
    }
    return ImageSetIngestReport(sessionId: 's1', lines: reportLines);
  }

  @override
  Future<ImageSetIngestSession> complete({
    required String libraryId,
    required String sessionId,
  }) async {
    _completed = true;
    return _current;
  }

  @override
  Future<ImageSetIngestSession> retireSource({
    required String libraryId,
    required String sessionId,
    required bool confirm,
  }) async {
    _retired = confirm;
    return _current;
  }
}

Future<void> _pick(WidgetTester tester, int dropdownIndex, String label) async {
  await tester.tap(
    find.byType(DropdownButtonFormField<String>).at(dropdownIndex),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

class _NoopEvents implements DomainEventPublisher {
  @override
  void publish(DomainEvent event) {}
}

List<Override> _overrides({
  required ImageSetIngestPort port,
  bool resourceMutation = true,
  List<ImageSet> sets = const <ImageSet>[
    ImageSet(
      imageSetId: 'alpha-id',
      libraryId: 'lib',
      relativePath: 'alpha',
      name: 'alpha',
      isRoot: false,
    ),
  ],
}) => <Override>[
  imageSetIngestPortProvider.overrideWithValue(port),
  imageSetIngestUseCaseProvider.overrideWithValue(
    ImageSetIngestUseCase(port, _NoopEvents()),
  ),
  imageSetLibraryGatesQueryProvider.overrideWithValue(
    (String libraryId) async =>
        ImageSetLibraryGates(resourceMutation: resourceMutation),
  ),
  imageSetListQueryProvider.overrideWithValue((String libraryId) async => sets),
];

void main() {
  testWidgets('runs ingest through report, completion and source deletion', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(port: _FakeIngestPort()),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'pics/a.zip');
    await _pick(tester, 1, 'alpha');
    await tester.tap(find.text('开始导入'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('运行'));
    await tester.pumpAndSettle();
    expect(find.text('a.jpg'), findsOneWidget);
    expect(find.text('已导入'), findsOneWidget);
    expect(find.text('非图片，已跳过'), findsOneWidget);

    await tester.tap(find.text('标记完成'));
    await tester.pumpAndSettle();
    expect(find.text('已标记完成'), findsOneWidget);

    await tester.tap(find.text('删除源压缩包'));
    await tester.pumpAndSettle();
    expect(find.text('删除源压缩包？'), findsOneWidget);
    await tester.tap(find.text('删除源压缩包').last);
    await tester.pumpAndSettle();
    expect(find.text('源压缩包已删除'), findsOneWidget);
  });

  testWidgets('disables start with reason when resource mutation is off', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(port: _FakeIngestPort(), resourceMutation: false),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'pics/a.zip');
    await _pick(tester, 1, 'alpha');
    expect(find.text('请先在库设置中开启「允许资源变更」再导入压缩包'), findsOneWidget);
    final FilledButton start = tester.widget(
      find.widgetWithText(FilledButton, '开始导入'),
    );
    expect(start.onPressed, isNull);
  });

  testWidgets(
    'pauses run with reason when resumed session target is set-trashed',
    (WidgetTester tester) async {
      await pumpLocalizedApp(
        tester,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: ImageSetIngestSheet(
              libraryId: 'lib',
              initialSession: ImageSetIngestSession(
                sessionId: 'trashed-target',
                libraryId: 'lib',
                sourceRelativePath: 'pics/a.zip',
                targetImageSetId: 'trashed-set',
                state: 'in_progress',
                sourceRetired: false,
              ),
            ),
          ),
        ),
        // Visible catalog excludes set-trash; target id is therefore missing.
        overrides: _overrides(
          port: _FakeIngestPort(),
          sets: const <ImageSet>[],
        ),
        wrapProviderScope: true,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ingestTargetTrashed')), findsOneWidget);
      expect(find.textContaining('目标图集已在回收站中'), findsOneWidget);
      final OutlinedButton run = tester.widget(
        find.widgetWithText(OutlinedButton, '运行'),
      );
      expect(run.onPressed, isNull);
    },
  );

  testWidgets('shows Core rejection as SnackBar when start fails', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(
        port: _FakeIngestPort(startError: AppException('图集资源变更未开启')),
      ),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'pics/a.zip');
    await _pick(tester, 1, 'alpha');
    await tester.tap(find.text('开始导入'));
    await tester.pumpAndSettle();

    expect(find.text('图集资源变更未开启'), findsOneWidget);
    expect(find.text('标记完成'), findsOneWidget);
    expect(find.text('运行结果会显示在这里'), findsOneWidget);
  });

  testWidgets('lists unfinished sessions and resumes one into run flow', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(
        port: _FakeIngestPort(
          open: const <ImageSetIngestSession>[
            ImageSetIngestSession(
              sessionId: 'p1',
              libraryId: 'lib',
              sourceRelativePath: 'pics/b.zip',
              targetImageSetId: 'alpha-id',
              state: 'in_progress',
              sourceRetired: false,
            ),
          ],
        ),
      ),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('pics/b.zip'), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);
    await tester.tap(find.text('恢复'));
    await tester.pumpAndSettle();

    final FilledButton start = tester.widget(
      find.widgetWithText(FilledButton, '开始导入'),
    );
    expect(start.onPressed, isNull);
    await tester.tap(find.text('运行'));
    await tester.pumpAndSettle();
    expect(find.text('a.jpg'), findsOneWidget);
  });

  testWidgets('shows empty state when no unfinished session exists', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(port: _FakeIngestPort()),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    expect(find.text('没有未完成的导入'), findsOneWidget);
  });

  testWidgets('cancels a running import at the member boundary', (
    WidgetTester tester,
  ) async {
    final _FakeIngestPort port = _FakeIngestPort(holdRun: true);
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(port: port),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'pics/a.zip');
    await _pick(tester, 1, 'alpha');
    await tester.tap(find.text('开始导入'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('运行'));
    await tester.pump();
    await tester.tap(find.text('取消导入'));
    await tester.pump();
    expect(find.text('正在取消…将在当前文件完成后停止'), findsOneWidget);
    expect(find.text('取消导入'), findsOneWidget);

    port.reachBoundary();
    await tester.pumpAndSettle();
    expect(find.text('取消导入'), findsNothing);
    expect(find.text('已取消，已导入 1 个，会话仍为进行中'), findsOneWidget);
    expect(find.text('未导入，已取消'), findsOneWidget);
    expect(find.text('已导入'), findsOneWidget);
  });

  testWidgets('shows progress while a run is in flight', (
    WidgetTester tester,
  ) async {
    final _FakeIngestPort port = _FakeIngestPort(holdRun: true);
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(port: port),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'pics/a.zip');
    await _pick(tester, 1, 'alpha');
    await tester.tap(find.text('开始导入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('运行'));
    await tester.pump();

    expect(find.byKey(const Key('ingestProgress')), findsOneWidget);
    expect(find.text('正在导入…'), findsOneWidget);
    expect(find.text('取消导入'), findsOneWidget);

    port.reachBoundary();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ingestProgress')), findsNothing);
  });

  testWidgets('defaults target to the containing image set', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(
        port: _FakeIngestPort(
          archives: const <String>['root.zip', 'alpha/pack.zip'],
        ),
      ),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'alpha/pack.zip');
    FilledButton start = tester.widget(
      find.widgetWithText(FilledButton, '开始导入'),
    );
    expect(start.onPressed, isNotNull);

    await _pick(tester, 0, 'root.zip');
    start = tester.widget(find.widgetWithText(FilledButton, '开始导入'));
    expect(start.onPressed, isNull);
  });

  testWidgets('lists blocked_by_trash lines in the report', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const Scaffold(
        body: SingleChildScrollView(
          child: ImageSetIngestSheet(libraryId: 'lib'),
        ),
      ),
      overrides: _overrides(
        port: _FakeIngestPort(
          reportLines: const <ImageSetIngestReportLine>[
            ImageSetIngestReportLine(name: 'kept.jpg', outcome: 'extracted'),
            ImageSetIngestReportLine(
              name: 'trashed.jpg',
              outcome: 'blocked_by_trash',
            ),
            ImageSetIngestReportLine(
              name: 'dup.jpg',
              outcome: 'skipped_collision',
            ),
          ],
        ),
      ),
      wrapProviderScope: true,
    );
    await tester.pumpAndSettle();

    await _pick(tester, 0, 'pics/a.zip');
    await _pick(tester, 1, 'alpha');
    await tester.tap(find.text('开始导入'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('运行'));
    await tester.pumpAndSettle();

    expect(find.text('kept.jpg'), findsOneWidget);
    expect(find.text('trashed.jpg'), findsOneWidget);
    expect(find.text('被回收站页面占用'), findsOneWidget);
    expect(find.text('同名冲突，已跳过'), findsOneWidget);
  });
}
