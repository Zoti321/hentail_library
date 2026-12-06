import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../widgetbook/hosts/md3e_image_set_ingest_sheet_lab_host.dart';
import '../support/pump_localized_app.dart';

void main() {
  testWidgets('in_progress lab shows progress', (WidgetTester tester) async {
    await pumpLocalizedApp(tester, home: const ImageSetIngestSheetLabHost());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('ingestProgress')), findsOneWidget);
    expect(find.text('正在导入…'), findsOneWidget);
    expect(find.text('取消导入'), findsOneWidget);
  });

  testWidgets('completed lab shows report and complete badge', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const ImageSetIngestSheetLabHost(
        scenario: ImageSetIngestLabScenario.completed,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('已标记完成'), findsOneWidget);
    expect(find.text('a.jpg'), findsOneWidget);
    expect(find.text('同名冲突，已跳过'), findsOneWidget);
    expect(find.text('非图片，已跳过'), findsOneWidget);
  });

  testWidgets('blocked_by_trash lab lists the blocked line', (
    WidgetTester tester,
  ) async {
    await pumpLocalizedApp(
      tester,
      home: const ImageSetIngestSheetLabHost(
        scenario: ImageSetIngestLabScenario.blockedByTrash,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('trashed.jpg'), findsOneWidget);
    expect(find.text('被回收站页面占用'), findsOneWidget);
    expect(find.text('已标记完成'), findsNothing);
  });
}
