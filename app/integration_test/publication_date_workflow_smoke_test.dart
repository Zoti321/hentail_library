import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:hentai_library/design-system/design_system.dart';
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
    const modelRoot = String.fromEnvironment('OCR_MODEL_ROOT');
    OfflineOcrEngine newEngine() => OfflineOcrEngine(
      modelRoot: modelRoot.isEmpty ? null : Directory(modelRoot),
    );
    var engine = newEngine();
    var gateway = FrbPublicationRecognitionGateway(engine);
    final previousHttpOverrides = HttpOverrides.current;
    addTearDown(() async {
      HttpOverrides.global = previousHttpOverrides;
      await gateway.dispose();
    });
    late RecognitionReport report;
    late String comicId;
    late String firstEditionId;
    late String draftOnlyId;
    late String libraryId;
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
      final firstEdition = await Directory('${resources.path}/first-edition')
          .create();
      final firstImage = img.Image(width: 1100, height: 220);
      img.fill(firstImage, color: img.ColorRgb8(255, 255, 255));
      img.drawString(
        firstImage,
        'First published: 2022-06-17',
        font: img.arial48,
        x: 24,
        y: 64,
        color: img.ColorRgb8(0, 0, 0),
      );
      await File('${firstEdition.path}/001.png')
          .writeAsBytes(img.encodePng(firstImage));
      final draftOnly = await Directory('${resources.path}/draft-only')
          .create();
      await File('${draftOnly.path}/001.png')
          .writeAsBytes(img.encodePng(firstImage));
      await RustLib.init();
      initDbFrb(appDataDir: root.path, dbFileName: 'isolated');
      final library = createLocalLibraryFrb(
        rootPath: resources.path,
        name: 'Synthetic acceptance',
      );
      libraryId = library.libraryId;
      await syncLibraryFrb(
        handle: createSyncHandleFrb(),
        scanMode: SyncScanModeDto.full,
        syncAll: false,
        targetLibraryId: library.libraryId,
        credentials: [],
      ).drain<void>();
      comicId = comicIdFromPathFrb(rawPath: book.path);
      firstEditionId = comicIdFromPathFrb(rawPath: firstEdition.path);
      draftOnlyId = comicIdFromPathFrb(rawPath: draftOnly.path);
      expect((await findComicByIdFrb(comicId: comicId))!.publishedAt, isNull);
      if (modelRoot.isEmpty) {
        await gateway.prepare();
      }
      expect(await gateway.ready(), isTrue);
      // Reopen persisted models without an existing worker or any HTTP client.
      // Keep this installation: a driver reinstall may clear application data.
      await gateway.dispose();
      HttpOverrides.global = _RejectNetwork();
      engine = newEngine();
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
    // On phones the lazy report list may not have built the last tile yet.
    await tester.scrollUntilVisible(
      find.text('synthetic-book'),
      160,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('synthetic-book'));
    await tester.pumpAndSettle();
    final review = find.widgetWithText(TextButton, 'Review');
    await Scrollable.ensureVisible(tester.element(review), alignment: 0.5);
    await tester.pumpAndSettle();
    expect(review.hitTestable(), findsOneWidget);
    await tester.tap(review);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Confirm');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    final candidates = find.byType(DropdownButtonFormField<int>);
    await tester.ensureVisible(candidates);
    await tester.pumpAndSettle();
    await tester.tap(candidates);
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
      // This uses a second untouched Comic and actual OCR, so default report-only
      // behavior and explicit automatic filling see the same first-edition image.
      final confirmationTask = await gateway.start(
        libraryId: libraryId,
        comicIds: [firstEditionId],
        trailingPages: 10,
        requireConfirmation: true,
      );
      final confirmationReport = await gateway.run(confirmationTask).last;
      expect(confirmationReport.latestEntries.single.safeToAccept, isTrue);
      var firstComic = (await findComicByIdFrb(comicId: firstEditionId))!;
      expect(firstComic.publishedAt, isNull);
      expect(firstComic.locks.publishedAt, isFalse);
      final automaticTask = await gateway.start(
        libraryId: libraryId,
        comicIds: [firstEditionId],
        trailingPages: 10,
        requireConfirmation: false,
      );
      final automatic = await gateway.run(automaticTask).last;
      expect(automatic.latestEntries.single.outcome, 'Applied');
      final expectedDate = DateTime.utc(2022, 6, 17).millisecondsSinceEpoch;
      firstComic = (await findComicByIdFrb(comicId: firstEditionId))!;
      expect(firstComic.publishedAt, expectedDate);
      expect(firstComic.locks.publishedAt, isTrue);
      final appliedWire = jsonDecode(
        await publicationDateReportFrb(taskId: automatic.id),
      ) as Map<String, dynamic>;
      expect(
        (appliedWire['entries'] as List).single['decisions'],
        hasLength(1),
      );
      // A fresh gateway and worker reopen the persisted report; rerunning a
      // terminal task must not create another automatic decision/write.
      await gateway.dispose();
      engine = newEngine();
      gateway = FrbPublicationRecognitionGateway(engine);
      final restored = await gateway.refresh(automatic.id);
      expect(restored.latestEntries.single.outcome, 'Applied');
      final rerun = await gateway.run(restored).last;
      expect(rerun.latestEntries.single.outcome, 'Applied');
      final reopenedWire = jsonDecode(
        await publicationDateReportFrb(taskId: automatic.id),
      ) as Map<String, dynamic>;
      expect(
        (reopenedWire['entries'] as List).single['decisions'],
        hasLength(1),
      );
      firstComic = (await findComicByIdFrb(comicId: firstEditionId))!;
      expect(firstComic.publishedAt, expectedDate);
      expect(firstComic.locks.publishedAt, isTrue);
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    // Exercise the contextual editor action with real native inference on an
    // untouched Comic. Selection changes only this local draft; removing the
    // editor without Save must leave the database date and lock unchanged.
    late Set<String> previousReports;
    await tester.runAsync(() async {
      previousReports = (await gateway.reports()).map((r) => r.id).toSet();
      final untouched = (await findComicByIdFrb(comicId: draftOnlyId))!;
      expect(untouched.publishedAt, isNull);
      expect(untouched.locks.publishedAt, isFalse);
    });
    DateTime? draftDate;
    await pumpLocalizedApp(
      tester,
      locale: const Locale('en'),
      overrides: [
        publicationRecognitionGatewayProvider.overrideWithValue(gateway),
      ],
      home: M3ETheme(
        data: assembleAppTheme(Brightness.light).m3e,
        child: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (_, setDraftState) => PublicationDateRecognitionAssist(
                comicId: draftOnlyId,
                draftDate: draftDate?.toIso8601String().substring(0, 10) ?? '',
                onDateSelected: (date) => setDraftState(() => draftDate = date),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recognize from copyright pages'));
    // Native model verification and OCR do not schedule continuous Flutter
    // frames. Wait with a wall-clock budget, pumping between asynchronous work.
    Future<void> waitFor(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(minutes: 3));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      expect(condition(), isTrue);
    }

    await tester.pump();
    await waitFor(() => find.text('2022-06-17').evaluate().isNotEmpty);
    expect(draftDate, isNull);
    await tester.ensureVisible(find.text('2022-06-17'));
    // AnimatedSize clips the candidate until the assist panel has expanded.
    await tester.pumpAndSettle();
    expect(find.text('2022-06-17').hitTestable(), findsOneWidget);
    await tester.tap(find.text('2022-06-17'));
    await tester.pump();
    expect(draftDate, DateTime(2022, 6, 17));
    expect(find.text('Date added to draft · 2022-06-17'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final untouched = (await findComicByIdFrb(comicId: draftOnlyId))!;
      expect(untouched.publishedAt, isNull);
      expect(untouched.locks.publishedAt, isFalse);
      final newReport = (await gateway.reports())
          .where((r) => !previousReports.contains(r.id))
          .single;
      expect(newReport.latestEntries.single.comicId, draftOnlyId);
      expect(newReport.latestEntries.single.outcome, 'ReviewNeeded');
      final wire = jsonDecode(
        await publicationDateReportFrb(taskId: newReport.id),
      ) as Map<String, dynamic>;
      expect((wire['entries'] as List).single['decisions'], isEmpty);
    });
  }, timeout: const Timeout(Duration(minutes: 10)));
}

class _RejectNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    throw StateError('Prepared OCR workflow must not create an HTTP client');
  }
}
