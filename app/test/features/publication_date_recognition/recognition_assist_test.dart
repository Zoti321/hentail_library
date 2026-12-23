import 'dart:io';
import 'dart:async';

import 'package:flutter/services.dart';

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/public.dart';

import '../../support/pump_localized_app.dart';
import '../../support/recognition_dialog_fixtures.dart'
    show FakeRecognitionGateway;

class _CandidateGateway extends FakeRecognitionGateway {
  @override
  Stream<RecognitionReport> run(RecognitionReport report) async* {
    yield RecognitionReport(
      id: report.id,
      libraryId: report.libraryId,
      state: 'Complete',
      entries: const [
        RecognitionEntry(
          comicId: 'comic',
          path: 'book',
          attempt: 1,
          outcome: 'ReviewNeeded',
          oldDate: null,
          locked: false,
          candidates: [
            RecognitionCandidate(
              index: 0,
              date: '2024-06-15',
              text: 'First published 2024-06-15',
              status: 'FirstPublication',
            ),
            RecognitionCandidate(
              index: 1,
              date: '2024-06',
              text: 'Partial evidence',
              status: 'Ambiguous',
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

class _HeldStartGateway extends FakeRecognitionGateway {
  final finish = Completer<RecognitionReport>();
  final cancelled = <String>[];
  @override
  Future<RecognitionReport> start({
    required String libraryId,
    List<String>? comicIds,
    required int trailingPages,
    required bool requireConfirmation,
  }) => finish.future;
  @override
  Future<void> cancel(String id) async {
    cancelled.add(id);
  }
}

void main() {
  testWidgets('one action prepares missing models and shows only a result', (
    tester,
  ) async {
    final gateway = FakeRecognitionGateway()..isReady = false;
    await pumpLocalizedApp(
      tester,
      locale: const Locale('en'),
      overrides: [
        publicationRecognitionGatewayProvider.overrideWithValue(gateway),
      ],
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body: PublicationDateRecognitionAssist(
            comicId: 'comic',
            draftDate: '',
            onDateSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.preparations, 0);
    await tester.tap(find.text('Recognize from copyright pages'));
    await tester.pumpAndSettle();
    expect(gateway.preparations, 1);
    expect(gateway.runs, 1);
    expect(find.text('No date found'), findsOneWidget);
    expect(find.text('Scan options'), findsNothing);
    expect(find.text('Prepare models / retry'), findsNothing);
    expect(find.byType(AnimatedSize), findsNothing);
  });

  testWidgets('readiness failure is concise and retryable', (tester) async {
    final gateway = FakeRecognitionGateway()
      ..readinessError = StateError('private native diagnostic');
    await pumpLocalizedApp(
      tester,
      locale: const Locale('en'),
      overrides: [
        publicationRecognitionGatewayProvider.overrideWithValue(gateway),
      ],
      home: Scaffold(
        body: PublicationDateRecognitionAssist(
          comicId: 'comic',
          draftDate: '',
          onDateSelected: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recognize from copyright pages'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private native'), findsNothing);
    expect(find.text('Failed to load. Please retry.'), findsOneWidget);
    gateway.readinessError = null;
    await tester.tap(find.text('Recognize again'));
    await tester.pumpAndSettle();
    expect(gateway.runs, 1);
  });

  testWidgets('closing and reopening retains running work and cached results', (
    tester,
  ) async {
    final gateway = _HeldStartGateway();
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await pumpLocalizedApp(
      tester,
      locale: const Locale('en'),
      overrides: [
        publicationRecognitionGatewayProvider.overrideWithValue(gateway),
      ],
      home: Scaffold(
        body: ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder: (_, show, _) => show
              ? PublicationDateRecognitionAssist(
                  comicId: 'comic',
                  draftDate: '',
                  onDateSelected: (_) {},
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recognize from copyright pages'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    visible.value = false;
    await tester.pump();
    visible.value = true;
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gateway.finish.complete(
      RecognitionReport(
        id: 'held',
        libraryId: 'library',
        state: 'Pending',
        entries: const [],
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.cancelled, isEmpty);
    expect(gateway.runs, 1);
    visible.value = false;
    await tester.pump();
    visible.value = true;
    await tester.pumpAndSettle();
    expect(find.text('No date found'), findsOneWidget);
    expect(find.text('Recognize again'), findsOneWidget);
    expect(gateway.runs, 1);
    await tester.pump(const Duration(minutes: 30));
    await tester.pumpAndSettle();
    expect(find.text('No date found'), findsNothing);
    expect(find.text('Recognize from copyright pages'), findsOneWidget);
    expect(gateway.runs, 1);
    await tester.tap(find.text('Recognize from copyright pages'));
    await tester.pumpAndSettle();
    expect(gateway.runs, 2);
  });
  testWidgets(
    'inline suggestion only fills draft and always requests confirmation',
    (tester) async {
      const capture = String.fromEnvironment('OCR_ASSIST_CAPTURE');
      if (capture.isNotEmpty) {
        final font = FontLoader(kAppFontFamily)
          ..addFont(
            rootBundle.load('assets/fonts/NotoSans-VariableFont_wdth_wght.ttf'),
          );
        await font.load();
        final fallback = FontLoader('Ahem')
          ..addFont(
            rootBundle.load('assets/fonts/NotoSans-VariableFont_wdth_wght.ttf'),
          );
        await fallback.load();
        final icons = FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
        await icons.load();
      }
      configureTestView(tester, const Size(360, 900));
      final boundaryKey = GlobalKey();
      final gateway = _CandidateGateway();
      DateTime? selected;
      final draftDate = ValueNotifier('');
      addTearDown(draftDate.dispose);
      await pumpLocalizedApp(
        tester,
        locale: const Locale('en'),
        overrides: [
          publicationRecognitionGatewayProvider.overrideWithValue(gateway),
        ],
        home: RepaintBoundary(
          key: boundaryKey,
          child: M3ETheme(
            data: assembleAppTheme(Brightness.light).m3e,
            child: MediaQuery(
              data: MediaQueryData.fromView(tester.view)
                  .copyWith(textScaler: TextScaler.linear(1.3)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: ValueListenableBuilder<String>(
                    valueListenable: draftDate,
                    builder: (_, value, _) => PublicationDateRecognitionAssist(
                      comicId: 'comic',
                      draftDate: value,
                      onDateSelected: (date) {
                        selected = date;
                        draftDate.value = date.toIso8601String().substring(
                          0,
                          10,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start recognition'), findsNothing);
      await tester.tap(find.text('Recognize from copyright pages'));
      await tester.pumpAndSettle();

      expect(gateway.starts.single.confirm, isTrue);
      expect(gateway.starts.single.pages, 10);
      expect(gateway.starts.single.ids, ['comic']);
      expect(selected, isNull);
      expect(find.text('First-publication evidence'), findsNothing);
      expect(find.text('2024-06'), findsNothing);
      expect(find.text('2024-06-15'), findsOneWidget);
      expect(find.text('View source evidence'), findsNothing);
      if (capture.isNotEmpty) {
        await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$capture.candidates.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.tap(find.text('2024-06-15'));
      await tester.pumpAndSettle();
      expect(selected, DateTime(2024, 6, 15));
      expect(find.text('Date added to draft · 2024-06-15'), findsOneWidget);
      expect(find.text('Use this date'), findsNothing);
      expect(gateway.reviews, isEmpty);
      expect(gateway.preparations, 0);
      expect(find.byType(AlertDialog), findsNothing);
      // Manual correction or clearing must not retain stale OCR feedback.
      draftDate.value = '2024-06-16';
      await tester.pumpAndSettle();
      expect(find.text('Date added to draft · 2024-06-15'), findsNothing);
      draftDate.value = '';
      await tester.pumpAndSettle();
      expect(find.text('Date added to draft · 2024-06-15'), findsNothing);
      if (capture.isNotEmpty) {
        await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(capture).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );
}
