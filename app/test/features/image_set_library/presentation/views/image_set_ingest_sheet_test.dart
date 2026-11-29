import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_ingest.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_library_gates.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_ingest_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_ingest_sheet.dart';
import 'package:hentai_library/shared/application/errors/app_exception.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../../support/pump_localized_app.dart';

class _FakeIngestPort implements ImageSetIngestPort {
  _FakeIngestPort({this.startError});

  final Object? startError;
  bool _completed = false;
  bool _retired = false;

  @override
  Future<List<String>> listSourceArchives({required String libraryId}) async =>
      <String>['pics/a.zip'];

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
  }) async => const ImageSetIngestReport(
    sessionId: 's1',
    lines: <ImageSetIngestReportLine>[
      ImageSetIngestReportLine(name: 'a.jpg', outcome: 'extracted'),
      ImageSetIngestReportLine(name: 'notes.txt', outcome: 'skipped_non_image'),
    ],
  );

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

List<Override> _overrides({
  required ImageSetIngestPort port,
  bool resourceMutation = true,
}) => <Override>[
  imageSetIngestPortProvider.overrideWithValue(port),
  imageSetLibraryGatesQueryProvider.overrideWithValue(
    (String libraryId) async =>
        ImageSetLibraryGates(resourceMutation: resourceMutation),
  ),
  imageSetListQueryProvider.overrideWithValue(
    (String libraryId) async => const <ImageSet>[
      ImageSet(
        imageSetId: 'alpha-id',
        libraryId: 'lib',
        relativePath: 'alpha',
        name: 'alpha',
        isRoot: false,
      ),
    ],
  ),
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
}
