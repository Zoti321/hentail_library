import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/recognition_review.dart';
import '../../domain/recognition.dart';
import 'recognition_gateway_provider.dart';

/// Profile-scoped sessions survive editor routes, but never survive app restart.
final recognitionAssistSessionProvider =
    Provider.family<RecognitionAssistSession, String>((ref, id) {
      final session = RecognitionAssistSession(
        ref.watch(publicationRecognitionGatewayProvider),
        id,
      );
      ref.onDispose(session.dispose);
      return session;
    });

class RecognitionAssistSession extends ChangeNotifier {
  RecognitionAssistSession(this.gateway, this.comicId);
  final PublicationRecognitionGateway gateway;
  final String comicId;
  static const cacheLifetime = Duration(minutes: 30);
  bool busy = false, _disposed = false, _preparing = false;
  String? outcome;
  List<String> dates = [];
  RecognitionReport? _report;
  Timer? _expiry;

  Future<void> recognize() async {
    if (busy || _disposed) return;
    _expiry?.cancel();
    busy = true;
    outcome = null;
    dates = [];
    _report = null;
    notifyListeners();
    try {
      final scope = await gateway.scopeForComic(comicId);
      if (_disposed) return;
      if (!scope.supported) {
        outcome = 'unsupported';
        return;
      }
      final ready = await gateway.ready();
      if (_disposed) return;
      if (!ready) {
        _preparing = true;
        await gateway.prepare();
        _preparing = false;
      }
      if (_disposed) return;
      final task = await gateway.start(
        libraryId: scope.libraryId,
        comicIds: [comicId],
        trailingPages: 10,
        requireConfirmation: true,
      );
      _report = task;
      if (_disposed) {
        await gateway.cancel(task.id);
        return;
      }
      await for (final report in gateway.run(task)) {
        if (_disposed) break;
        _report = report;
      }
      if (_disposed) return;
      final entry = _report?.latestEntries.firstOrNull;
      dates = [
        for (final candidate
            in entry?.distinctCandidates ?? <RecognitionCandidate>[])
          if (candidate.date case final date?
              when candidate.status != 'Excluded' &&
                  validRecognitionCorrection(date))
            date,
      ];
      outcome = dates.isNotEmpty
          ? 'result'
          : entry?.needsRetry == true
          ? 'failed'
          : 'empty';
    } on Object {
      if (!_disposed) outcome = 'failed';
    } finally {
      _preparing = false;
      if (!_disposed) {
        busy = false;
        notifyListeners();
        _expiry = Timer(cacheLifetime, () {
          dates = [];
          outcome = null;
          _report = null;
          notifyListeners();
        });
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _expiry?.cancel();
    final Object preparation = gateway;
    if (_preparing && preparation is PublicationModelPreparationCancellation) {
      preparation.cancelPreparation();
    }
    if (busy && _report != null) {
      unawaited(gateway.cancel(_report!.id).catchError((Object _) {}));
    }
    super.dispose();
  }
}
