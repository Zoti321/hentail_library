import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/series/presentation/views/series_detail/series_detail_layout.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:widgetbook/widgetbook.dart';

import '../../widgetbook/catalog/widgetbook_directories.dart';
import '../../widgetbook/shell/md3e_widgetbook_app.dart';
import '../../widgetbook/hosts/md3e_series_reorder_lab_host.dart';
import '../support/test_view.dart';

void main() {
  for (final scenario in SeriesReorderScenario.values) {
    testWidgets('actual Widgetbook Series reorder ${scenario.name}', (
      tester,
    ) async {
      configureTestView(tester, const Size(1280, 900));
      final directories = buildWidgetbookDirectories();
      final root = WidgetbookRoot(children: directories);
      final useCase = root.leaves.whereType<WidgetbookUseCase>().singleWhere(
        (node) =>
            node.name == scenario.label &&
            node.nodesPath.any((parent) => parent.name == 'SeriesDetailLayout'),
      );
      await tester.pumpWidget(
        Widgetbook(
          initialRoute: Uri(
            path: '/',
            queryParameters: {'path': useCase.path, 'preview': 'true'},
          ).toString(),
          directories: directories,
          appBuilder: md3eWidgetbookAppBuilder,
        ),
      );
      await tester.pumpAndSettle();
      final labels = AppLocalizations.of(
        tester.element(find.byType(SeriesDetailLayout)),
      );
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.seriesReorderEnter));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_forward).first);
      await tester.pump();
      expect(find.text(labels.seriesReorderSaving), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      if (scenario == SeriesReorderScenario.readError) {
        expect(find.text(labels.seriesReorderRefreshFailed), findsOneWidget);
        await tester.tap(find.text(labels.commonRetry));
        await tester.pumpAndSettle();
        expect(find.text(labels.seriesReorderRefreshFailed), findsNothing);
      } else if (scenario == SeriesReorderScenario.writeError) {
        expect(find.text(labels.seriesReorderPersistFailed), findsOneWidget);
      } else {
        expect(find.text(labels.seriesReorderSaved(2)), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final state in ['Loaded', 'Loading', 'Error', 'Empty']) {
    testWidgets('actual Widgetbook facet preview: $state', (tester) async {
      configureTestView(tester, const Size(1280, 900));
      final directories = buildWidgetbookDirectories();
      final root = WidgetbookRoot(children: directories);
      final useCase = root.leaves.whereType<WidgetbookUseCase>().singleWhere(
        (node) => node.nodesPath.any(
          (parent) => parent.name == 'FacetMultiSelectField',
        ),
      );
      await tester.pumpWidget(
        Widgetbook(
          initialRoute: Uri(
            path: '/',
            queryParameters: {
              'path': useCase.path,
              'knobs': '{Candidates:$state}',
              'preview': 'true',
            },
          ).toString(),
          directories: directories,
          appBuilder: md3eWidgetbookAppBuilder,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsOneWidget);
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      if (state == 'Loading') {
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      } else {
        await tester.pumpAndSettle();
        switch (state) {
          case 'Loaded':
            // Selected names remain visible in both the chip and candidate list.
            expect(find.text('深海'), findsNWidgets(2));
            await tester.enterText(find.byType(EditableText), 'tsg');
            await tester.pumpAndSettle();
            expect(find.text('图书馆'), findsOneWidget);
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pumpAndSettle();
            expect(find.text('图书馆'), findsNWidgets(2));
            await tester.tap(
              find.byKey(FacetMultiSelectField.clearAllButtonKey),
            );
            await tester.pumpAndSettle();
            expect(
              find.byKey(FacetMultiSelectField.clearAllButtonKey),
              findsNothing,
            );
          case 'Error':
            expect(find.text('作者列表加载失败'), findsOneWidget);
            expect(find.text('重试'), findsOneWidget);
          case 'Empty':
            expect(find.text('暂无作者'), findsOneWidget);
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
