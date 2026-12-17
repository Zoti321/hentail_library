import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/offline_ocr_engine.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';
import 'package:hentai_library/features/publication_date_recognition/public.dart';
import 'package:hentai_library/src/rust/api/comic.dart';
import 'package:hentai_library/src/rust/api/library.dart';
import 'package:hentai_library/src/rust/api/publication_date_recognition.dart';
import 'package:hentai_library/src/rust/api/sync.dart';
import 'package:hentai_library/src/rust/frb_generated.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';

import '../test/support/pump_localized_app.dart';

/// Runs the production native library, real OCR and review UI on isolated data.
/// No installed Library or user artwork is read or changed.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native OCR report can be reviewed, saved and reopened', (
    tester,
  ) async {
    var engine = OfflineOcrEngine();
    var gateway = FrbPublicationRecognitionGateway(engine);
    final previousHttpOverrides = HttpOverrides.current;
    addTearDown(() async {
      HttpOverrides.global = previousHttpOverrides;
      await gateway.dispose();
    });
    late RecognitionReport report;
    late String comicId;
    await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('eromi-ocr-workflow-');
      final resources = await Directory('${root.path}/resources').create();
      final book = await Directory('${resources.path}/synthetic-book').create();
      final image = img.Image(width: 1100, height: 220);
      img.fill(image, color: img.ColorRgb8(255, 255, 255));
      img.drawString(
        image,
        'Publication date: 2024-06-15',
        font: img.arial48,
        x: 24,
        y: 64,
        color: img.ColorRgb8(0, 0, 0),
      );
      await File('${book.path}/001.png').writeAsBytes(img.encodePng(image));
      await RustLib.init();
      initDbFrb(appDataDir: root.path, dbFileName: 'isolated');
      final library = createLocalLibraryFrb(
        rootPath: resources.path,
        name: 'Synthetic acceptance',
      );
      await syncLibraryFrb(
        handle: createSyncHandleFrb(),
        scanMode: SyncScanModeDto.full,
        syncAll: false,
        targetLibraryId: library.libraryId,
        credentials: [],
      ).drain<void>();
      comicId = comicIdFromPathFrb(rawPath: book.path);
      expect((await findComicByIdFrb(comicId: comicId))!.publishedAt, isNull);
      await gateway.prepare();
      expect(await gateway.ready(), isTrue);
      // Reopen persisted models without an existing worker or any HTTP client.
      // Keep this installation: a driver reinstall may clear application data.
      await gateway.dispose();
      HttpOverrides.global = _RejectNetwork();
      engine = OfflineOcrEngine();
      gateway = FrbPublicationRecognitionGateway(engine);
      expect(await gateway.ready(), isTrue);
      final task = await gateway.start(
        libraryId: library.libraryId,
        comicIds: [comicId],
        trailingPages: 10,
        requireConfirmation: true,
      );
      report = await gateway.run(task).last;
      final entry = report.latestEntries.single;
      expect(entry.outcome, 'ReviewNeeded');
      expect(
        entry.candidates.any((candidate) => candidate.date == '2024-06-15'),
        isTrue,
      );
      expect(
        entry.safeToAccept,
        isFalse,
        reason: 'No explicit first-edition context',
      );
      expect((await findComicByIdFrb(comicId: comicId))!.publishedAt, isNull);
    });

    await pumpLocalizedApp(
      tester,
      locale: const Locale('en'),
      home: Scaffold(
        body: PublicationDateRecognitionDialog(
          gateway: gateway,
          libraryId: report.libraryId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Report 1').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('synthetic-book'));
    await tester.tap(find.text('synthetic-book'));
    await tester.pumpAndSettle();
    final review = find.widgetWithText(TextButton, 'Review');
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024-06-15').last);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final saved = (await findComicByIdFrb(comicId: comicId))!;
      expect(
        saved.publishedAt,
        DateTime.utc(2024, 6, 15).millisecondsSinceEpoch,
      );
      expect(saved.locks.publishedAt, isTrue);
      final reopened = await gateway.refresh(report.id);
      expect(reopened.latestEntries.single.outcome, 'Applied');
      final entry = report.latestEntries.single;
      final candidate = entry.candidates.firstWhere(
        (candidate) => candidate.date == '2024-06-15',
      );
      final repeated = await gateway.review(report, [
        RecognitionReview(entry: entry, candidate: candidate.index),
      ]);
      expect(repeated.latestEntries.single.outcome, 'Applied');
      final wire = jsonDecode(
        await publicationDateReportFrb(taskId: report.id),
      ) as Map<String, dynamic>;
      expect((wire['entries'] as List).single['decisions'], hasLength(1));
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }, timeout: const Timeout(Duration(minutes: 10)));
}

class _RejectNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    throw StateError('Prepared OCR workflow must not create an HTTP client');
  }
}
