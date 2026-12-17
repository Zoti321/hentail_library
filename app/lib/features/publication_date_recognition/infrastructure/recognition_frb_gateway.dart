import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:hentai_library/src/rust/api/publication_date_recognition.dart'
    as native;

import '../domain/recognition.dart';
import 'offline_ocr_engine.dart';

class _RecognitionRun {
  _RecognitionRun(this.id);
  final String id;
  bool cancelled = false;
}

class FrbPublicationRecognitionGateway
    implements
        PublicationRecognitionGateway,
        PublicationModelPreparation,
        PublicationModelPreparationCancellation {
  FrbPublicationRecognitionGateway(this.engine, {this.onApplied});
  final OfflineOcrEngine engine;
  final void Function(Set<String>)? onApplied;
  final _notifiedReceipts = <String>{};
  int _sequence = 0;
  final _decisionKeys = <String, String>{};
  final _pendingStarts = <String, String>{};
  _RecognitionRun? _activeRun;
  bool _disposed = false;
  Future<void>? _disposal;

  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    try {
      final run = _activeRun;
      if (run != null) await cancel(run.id);
    } finally {
      await engine.dispose();
    }
  }

  @override
  Future<({String libraryId, bool supported})> scopeForComic(
    String comicId,
  ) async {
    final data = jsonDecode(
      await native.publicationDateComicScopeFrb(comicId: comicId),
    ) as Map<String, dynamic>;
    return (
      libraryId: data['library_id'] as String,
      supported: data['supported'] as bool,
    );
  }

  String _identity() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  @override
  Future<bool> ready() async {
    final status =
        jsonDecode(await engine.availabilityJson()) as Map<String, dynamic>;
    for (final key in ['Unsupported', 'Failed']) {
      if (status[key] case final Map<String, dynamic> detail) {
        throw StateError(detail['detail'].toString());
      }
    }
    return status.containsKey('Ready');
  }

  @override
  Future<void> prepare() => engine.prepare();
  @override
  Future<void> prepareWithProgress(void Function(int, int?) onProgress) =>
      engine.prepare(onProgress: onProgress);
  @override
  void cancelPreparation() => engine.cancel();
  @override
  Future<List<RecognitionReport>> reports() async {
    final reports = await native.listPublicationDateReportsFrb();
    return [for (final report in reports) decodeRecognitionReport(report)];
  }

  @override
  Future<RecognitionReport> start({
    required String libraryId,
    List<String>? comicIds,
    required int trailingPages,
    required bool requireConfirmation,
  }) async {
    final parameters = {
      'library_id': libraryId,
      'comic_ids': comicIds,
      'trailing_pages': trailingPages,
      'require_confirmation': requireConfirmation,
    };
    final key = jsonEncode(parameters);
    final request = _pendingStarts.putIfAbsent(key, _identity);
    final report = decodeRecognitionReport(
      await native.startPublicationDateRecognitionFrb(
        configJson: jsonEncode({'request_id': request, ...parameters}),
      ),
    );
    _pendingStarts.remove(key);
    return report;
  }

  @override
  Future<RecognitionReport> refresh(String id) async => decodeRecognitionReport(
    await native.publicationDateReportFrb(taskId: id),
  );
  @override
  Stream<RecognitionReport> run(RecognitionReport report) async* {
    if (_disposed) throw StateError('OCR gateway is disposed');
    if (_activeRun != null) throw StateError('OCR task is already running');
    final run = _activeRun = _RecognitionRun(report.id);
    bool completed = false;
    var processedPages = 0;
    try {
      final baseline = jsonDecode(
        await native.publicationDateReportFrb(taskId: report.id),
      ) as Map<String, dynamic>;
      _reportReceipts(baseline, notify: false);
      final availability = await engine.availabilityJson();
      if (run.cancelled || _disposed) return;
      await for (final event in native.runPublicationDateRecognitionFrb(
        taskId: report.id,
        availabilityJson: availability,
      )) {
        final request = event.requestJson;
        if (request != null) {
          // A queued transport event can arrive after native cancellation. Do
          // not let recognize() reset the engine's cancellation for that event.
          if (run.cancelled || _disposed) continue;
          String response;
          try {
            response = await engine.recognize(request, event.imageBytes);
          } catch (error) {
            response = jsonEncode({
              'Failed': {
                'identity': jsonDecode(request),
                'detail': error.toString(),
              },
            });
          }
          if (await native.submitPublicationDateOcrFrb(resultJson: response)) {
            processedPages++;
          }
          final progress = await native.publicationDateReportFrb(
            taskId: report.id,
          );
          _reportReceipts(jsonDecode(progress) as Map<String, dynamic>);
          yield decodeRecognitionReport(
            progress,
            processedPages: processedPages,
          );
        }
        if (event.reportJson case final String result) {
          _reportReceipts(jsonDecode(result) as Map<String, dynamic>);
          completed = true;
          yield decodeRecognitionReport(result, processedPages: processedPages);
        }
      }
    } finally {
      try {
        if (!completed && !run.cancelled) await cancel(report.id);
      } finally {
        if (identical(_activeRun, run)) _activeRun = null;
      }
    }
  }

  void _reportReceipts(Map<String, dynamic> report, {bool notify = true}) {
    final receipts = <dynamic>[
      for (final entry in report['entries'] as List<dynamic>)
        ...(entry as Map<String, dynamic>)['decisions'] as List<dynamic>,
    ];
    _publishReceipts(receipts, notify: notify);
  }

  void _publishReceipts(List<dynamic> receipts, {bool notify = true}) {
    final ids = <String>{};
    for (final value in receipts) {
      final receipt = value as Map<String, dynamic>;
      final decision = receipt['decision'] as Map<String, dynamic>;
      if (receipt['outcome'] == 'Applied' &&
          _notifiedReceipts.add(decision['decision_id'] as String)) {
        ids.add(decision['comic_id'] as String);
      }
    }
    if (notify && !_disposed && ids.isNotEmpty) {
      onApplied?.call(ids);
    }
  }

  @override
  Future<void> cancel(String id) async {
    final run = _activeRun;
    if (run != null && run.id == id) {
      run.cancelled = true;
      engine.cancel();
    }
    await native.cancelPublicationDateRecognitionFrb(taskId: id);
  }

  @override
  Future<RecognitionReport> retry(String id, List<String> ids) async =>
      decodeRecognitionReport(
        await native.retryPublicationDateRecognitionFrb(
          taskId: id,
          comicIds: ids,
        ),
      );
  @override
  Future<RecognitionReport> review(
    RecognitionReport report,
    List<RecognitionReview> decisions,
  ) async {
    final batch = jsonDecode(
      await native.reviewPublicationDateRecognitionFrb(
        decisionsJson: jsonEncode([
          for (final decision in decisions)
            {
              'decision_id': _decisionKeys.putIfAbsent(
                jsonEncode([
                  report.id,
                  decision.entry.comicId,
                  decision.entry.attempt,
                  decision.candidate,
                  decision.correctedDate,
                  decision.reject,
                  decision.overwrite,
                ]),
                _identity,
              ),
              'task_id': report.id,
              'comic_id': decision.entry.comicId,
              'attempt': decision.entry.attempt,
              'allow_overwrite': decision.overwrite,
              'action': decision.reject
                  ? 'Reject'
                  : decision.correctedDate != null
                  ? {
                      'Correct': {'date': decision.correctedDate},
                    }
                  : {
                      'Accept': {'candidate_index': decision.candidate},
                    },
            },
        ]),
      ),
    ) as Map<String, dynamic>;
    _publishReceipts(batch['receipts'] as List<dynamic>);
    final failures = batch['failures'] as List<dynamic>;
    if (failures.isNotEmpty) {
      throw StateError(
        failures
            .map((dynamic value) => (value as Map<String, dynamic>)['error'])
            .join('\n'),
      );
    }
    return refresh(report.id);
  }

  @override
  Future<Uint8List> evidence(String taskId, RecognitionEntry entry, int page) =>
      native.loadPublicationDateEvidenceFrb(
        taskId: taskId,
        comicId: entry.comicId,
        attempt: entry.attempt,
        pageOrdinal: BigInt.from(page),
      );
}

RecognitionReport decodeRecognitionReport(String text, {int? processedPages}) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  final config = data['config'] as Map<String, dynamic>;
  return RecognitionReport(
    id: data['task_id'] as String,
    libraryId: config['library_id'] as String,
    state: data['state'] as String,
    processedPages: processedPages,
    entries: [
      for (final value in data['entries'] as List<dynamic>)
        _entry(value as Map<String, dynamic>),
    ],
  );
}

RecognitionEntry _entry(Map<String, dynamic> data) {
  final snapshot = data['snapshot'] as Map<String, dynamic>;
  final result = data['result'] as Map<String, dynamic>?;
  final extraction = result?['extraction'] as Map<String, dynamic>?;
  final assessment = data['assessment'] as Map<String, dynamic>?;
  final rawCandidates = extraction?['candidates'] as List<dynamic>? ?? [];
  final old = snapshot['published_at'] as int?;
  int? safe;
  final candidates = <RecognitionCandidate>[];
  for (var index = 0; index < rawCandidates.length; index++) {
    final value = rawCandidates[index] as Map<String, dynamic>;
    candidates.add(
      RecognitionCandidate(
        index: index,
        date: value['normalized_date'] as String?,
        text: value['raw_text'] as String,
        status: value['status'] as String,
      ),
    );
    if (extraction?['automatic_date'] != null &&
        value['timestamp_ms'] == extraction?['automatic_date'] &&
        value['status'] == 'FirstPublication') {
      safe = index;
    }
  }
  String? reviewedDate;
  final decisions = data['decisions'] as List<dynamic>;
  if (decisions.isNotEmpty) {
    final decision =
        (decisions.last as Map<String, dynamic>)['decision']
            as Map<String, dynamic>;
    final action = decision['action'];
    if (action is Map<String, dynamic>) {
      if (action['Correct'] case final Map<String, dynamic> correction) {
        reviewedDate = correction['date'] as String;
      } else if (action['Accept'] case final Map<String, dynamic> accept) {
        final index = accept['candidate_index'] as int;
        if (index >= 0 && index < candidates.length) {
          reviewedDate = candidates[index].date;
        }
      }
    }
  }
  return RecognitionEntry(
    reviewedDate: reviewedDate,
    extraction: assessment?['extraction'] as String?,
    execution:
        assessment?['execution'] as String? ??
        (result == null
            ? 'Pending'
            : data['outcome'] == 'Failed'
            ? 'Failed'
            : 'Complete'),
    autoApplyEligible: assessment?['auto_apply_eligible'] as bool?,
    autoApplyBlockers:
        (assessment?['auto_apply_blockers'] as List<dynamic>? ?? [])
            .cast<String>(),
    warnings: [
      for (final value in assessment?['warnings'] as List<dynamic>? ?? [])
        RecognitionWarning(
          page:
              ((value as Map<String, dynamic>)['page']
                      as Map<String, dynamic>)['ordinal']
                  as int,
          detail: value['detail'] as String,
        ),
    ],
    unresolvedReason: extraction?['unresolved_reason'] as String?,
    comicId: snapshot['comic_id'] as String,
    path: snapshot['path'] as String,
    attempt: data['attempt'] as int,
    outcome: data['outcome'] as String,
    oldDate: old == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(
            old,
            isUtc: true,
          ).toIso8601String().substring(0, 10),
    locked: snapshot['date_locked'] as bool,
    candidates: candidates,
    safeCandidate: safe,
    evidence: [
      for (final value in result?['observations'] as List<dynamic>? ?? [])
        _evidence(value as Map<String, dynamic>),
    ],
    errors: [
      for (final error
          in (assessment?['errors'] ?? result?['errors']) as List<dynamic>? ??
              [])
        error as String,
      for (final decision in data['decisions'] as List<dynamic>)
        if ((decision as Map<String, dynamic>)['error'] case final String error)
          error,
    ],
  );
}

RecognitionEvidence _evidence(Map<String, dynamic> observation) {
  final identity = observation['identity'] as Map<String, dynamic>;
  final page = identity['page'] as Map<String, dynamic>;
  final transform = observation['input_to_page'] as Map<String, dynamic>;
  final blocks = observation['blocks'] as List<dynamic>;
  ({double x, double y}) point(num x, num y) => (
    x:
        (transform['a'] as num).toDouble() * x +
        (transform['c'] as num).toDouble() * y +
        (transform['tx'] as num),
    y:
        (transform['b'] as num).toDouble() * x +
        (transform['d'] as num).toDouble() * y +
        (transform['ty'] as num),
  );
  return RecognitionEvidence(
    page: page['ordinal'] as int,
    text:
        observation['raw_text'] as String? ??
        blocks
            .map((dynamic block) => (block as Map<String, dynamic>)['raw_text'])
            .join('\n'),
    regions: [
      for (final value in blocks)
        if ((value as Map<String, dynamic>)['region']
            case final Map<String, dynamic> region)
          (() {
            final corners = [
              point(region['left'] as num, region['top'] as num),
              point(region['right'] as num, region['top'] as num),
              point(region['left'] as num, region['bottom'] as num),
              point(region['right'] as num, region['bottom'] as num),
            ];
            return (
              left: corners.map((p) => p.x).reduce(math.min),
              top: corners.map((p) => p.y).reduce(math.min),
              right: corners.map((p) => p.x).reduce(math.max),
              bottom: corners.map((p) => p.y).reduce(math.max),
            );
          })(),
    ],
  );
}
