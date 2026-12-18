import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic/domain/comic.dart';
import 'package:hentai_library/features/comic/presentation/actions/comic_metadata_edit_presenters.dart';
import 'package:hentai_library/features/publication_date_recognition/public.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../support/pump_localized_app.dart';
import 'recognition_dialog_test.dart' show FakeRecognitionGateway;

// Synthetic report data for layout inspection only. The dialog and field
// assistant are the actual production components; no model claim is made here.
class _LayoutGateway extends FakeRecognitionGateway {
  @override
  Stream<RecognitionReport> run(RecognitionReport report) async* {
    yield RecognitionReport(
      id: report.id,
      libraryId: report.libraryId,
      state: 'Complete',
      entries: const [
        RecognitionEntry(
          comicId: 'layout',
          path: 'synthetic',
          attempt: 1,
          outcome: 'ReviewNeeded',
          oldDate: null,
          locked: false,
          candidates: [
            RecognitionCandidate(
              index: 0,
              date: '2024-06-15',
              text: '初版发行 2024年6月15日',
              status: 'FirstPublication',
            ),
          ],
          evidence: [],
          errors: [],
          safeCandidate: 0,
        ),
      ],
    );
  }
}

void main() {
  const output = String.fromEnvironment('OCR_EDITOR_CAPTURE');
  for (final size in [const Size(1200, 1000), const Size(390, 900)]) {
    testWidgets('production metadata editor recognition at ${size.width}', (
      tester,
    ) async {
      for (final font in [
        (kAppFontFamily, 'NotoSansSC-VariableFont_wght.ttf'),
        ('NotoSansSC', 'NotoSansSC-VariableFont_wght.ttf'),
      ]) {
        await (FontLoader(
          font.$1,
        )..addFont(rootBundle.load('assets/fonts/${font.$2}'))).load();
      }
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      await (FontLoader(
            'packages/material_symbols_icons/MaterialSymbolsOutlined',
          )..addFont(
            rootBundle.load(
              'packages/material_symbols_icons/lib/fonts/MaterialSymbolsOutlined.ttf',
            ),
          ))
          .load();
      configureTestView(tester, size);
      final boundary = GlobalKey();
      final comic = Comic.restore(
        comicId: 'layout',
        path: '/synthetic.cbz',
        resourceType: ResourceType.cbz,
        resourceSize: 1,
        createdAt: DateTime.utc(2026),
        lastUpdatedAt: DateTime.utc(2026),
        title: '夏日短篇集',
        description: '原创合成内容，用于界面验证。',
        pageCount: 24,
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: ProviderScope(
            overrides: [
              publicationRecognitionGatewayProvider.overrideWithValue(
                _LayoutGateway(),
              ),
            ],
            child: M3ETheme(
              data: assembleAppTheme(Brightness.light).m3e,
              child: buildLocalizedTestMaterialApp(
                home: Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: TextButton(
                        onPressed: () => unawaited(
                          showComicMetadataEdit(context: context, comic: comic),
                        ),
                        child: const Text('打开编辑器'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // Capture the overlay too, using the actual app root boundary.
      await tester.tap(find.text('打开编辑器'));
      await tester.pumpAndSettle();
      final assist = find.byType(PublicationDateRecognitionAssist);
      if (size.width < 600) await tester.ensureVisible(assist);
      await tester.pumpAndSettle();
      // Restore the normal top position after locating the assistant.
      if (size.width >= 600) {
        await tester.ensureVisible(find.text('夏日短篇集'));
        await tester.pumpAndSettle();
      }
      Future<void> capture(String state) async {
        final renderBoundary =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await renderBoundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$output-${size.width.toInt()}-$state.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('closed');
      await tester.tap(find.text('从版权页识别'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('开始识别'));
      await tester.tap(find.text('开始识别'));
      await tester.pumpAndSettle();
      await capture('result');
      expect(find.text('2024-06-15'), findsOneWidget);
    }, skip: output.isEmpty);
  }
}
