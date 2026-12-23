import 'dart:typed_data';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/public.dart';

import 'pump_localized_app.dart';

class FakeRecognitionGateway implements PublicationRecognitionGateway {
  bool isReady = true;
  Object? readinessError;
  int runs = 0, preparations = 0;
  int? processedPages;
  final starts = <({int pages, bool confirm, List<String>? ids})>[];
  List<RecognitionReport> saved = [];
  final reviews = <RecognitionReview>[];
  @override
  Future<({String libraryId, bool supported})> scopeForComic(
    String comicId,
  ) async => (libraryId: 'library', supported: true);
  @override
  Future<bool> ready() async {
    if (readinessError case final Object error) throw error;
    return isReady;
  }

  @override
  Future<void> prepare() async {
    preparations++;
    isReady = true;
  }

  @override
  Future<List<RecognitionReport>> reports() async => saved;
  @override
  Future<RecognitionReport> start({
    required String libraryId,
    List<String>? comicIds,
    required int trailingPages,
    required bool requireConfirmation,
  }) async {
    starts.add((
      pages: trailingPages,
      confirm: requireConfirmation,
      ids: comicIds,
    ));
    final report = RecognitionReport(
      id: 'task-${starts.length}',
      libraryId: libraryId,
      state: 'Pending',
      entries: const [],
    );
    saved = [report];
    return report;
  }

  @override
  Stream<RecognitionReport> run(RecognitionReport report) async* {
    runs++;
    yield RecognitionReport(
      id: report.id,
      libraryId: report.libraryId,
      state: 'Complete',
      entries: report.entries,
      processedPages: processedPages,
    );
  }

  @override
  Future<RecognitionReport> refresh(String id) async =>
      saved.firstWhere((r) => r.id == id);
  @override
  Future<void> cancel(String id) async {}
  @override
  Future<RecognitionReport> retry(String id, List<String> ids) => refresh(id);
  @override
  Future<RecognitionReport> review(
    RecognitionReport report,
    List<RecognitionReview> decisions,
  ) async {
    reviews.addAll(decisions);
    return report;
  }

  @override
  Future<Uint8List> evidence(
    String taskId,
    RecognitionEntry entry,
    int page,
  ) async => throw StateError('Source changed');
}

class ProgressRecognitionGateway extends FakeRecognitionGateway
    implements PublicationModelPreparation {
  final finish = Completer<void>();
  @override
  Future<void> prepareWithProgress(void Function(int, int?) onProgress) async {
    onProgress(1048576, 2097152);
    await finish.future;
    isReady = true;
  }
}

class CancellablePreparationGateway extends ProgressRecognitionGateway
    implements PublicationModelPreparationCancellation {
  int cancellations = 0;
  @override
  void cancelPreparation() {
    cancellations++;
    if (!finish.isCompleted) {
      finish.completeError(StateError('Setup cancelled'));
    }
  }
}

Future<void> open(
  WidgetTester tester,
  FakeRecognitionGateway gateway, {
  List<String>? ids,
}) async {
  configureTestView(tester, const Size(1100, 900));
  await pumpLocalizedApp(
    tester,
    locale: const Locale('en'),
    home: PublicationDateRecognitionDialog(
      gateway: gateway,
      libraryId: 'library',
      comicIds: ids,
    ),
  );
  await tester.pumpAndSettle();
}
