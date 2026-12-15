import 'dart:async';

import 'package:hentai_library/features/library_admin/domain/library_scan_mode.dart';
import 'package:hentai_library/features/library_admin/domain/library_sync_plan_port.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';

/// The application owns status only. Rust owns the discovery data and validity.
abstract class LibrarySyncPlanSessions implements LibrarySyncPlanPort {
  final _sessions = <String, SyncPlanStatus>{};
  final _expiry = <String, Timer>{};
  final _changes = StreamController<List<SyncPlanStatus>>.broadcast();
  String reserve(String libraryId, ScanMode mode);
  Future<void> generate(SyncPlanKey key);
  void release(SyncPlanKey key);

  List<SyncPlanStatus> get _snapshot => List.unmodifiable(_sessions.values);
  @override
  Stream<List<SyncPlanStatus>> watch() => Stream.multi((sink) {
    sink.add(_snapshot);
    final subscription = _changes.stream.listen(sink.add, onDone: sink.close);
    sink.onCancel = subscription.cancel;
  });
  void _set(SyncPlanStatus status) {
    _sessions[status.key.libraryId] = status;
    _changes.add(_snapshot);
  }

  @override
  SyncPlanStatus ensure(String libraryId, ScanMode mode) {
    final old = _sessions[libraryId];
    if (old != null) {
      if (old.key.mode == mode &&
          (old.phase == SyncPlanPhase.ready ||
              old.phase == SyncPlanPhase.generating)) {
        return old;
      }
      discard(old.key);
    }
    final key = (
      libraryId: libraryId,
      mode: mode,
      id: reserve(libraryId, mode),
    );
    final status = SyncPlanStatus(key, SyncPlanPhase.generating);
    _set(status);
    unawaited(_run(status));
    return status;
  }

  Future<void> _run(SyncPlanStatus status) async {
    final key = status.key;
    try {
      await generate(key);
      if (_sessions[key.libraryId] != status) return;
      _expiry[key.libraryId] = Timer(
        const Duration(minutes: 30),
        () => discard(key),
      );
      _set(SyncPlanStatus(key, SyncPlanPhase.ready));
    } on Object catch (error) {
      if (_sessions[key.libraryId] != status) return;
      release(key);
      _set(
        SyncPlanStatus(
          key,
          SyncPlanPhase.failed,
          message: appErrorMessage(error),
        ),
      );
    }
  }

  @override
  void cancel(SyncPlanKey key) {
    final status = _sessions[key.libraryId];
    if (status?.key != key || status?.phase != SyncPlanPhase.generating) return;
    release(key);
    _set(SyncPlanStatus(key, SyncPlanPhase.cancelled));
  }

  @override
  void discard(SyncPlanKey key) {
    final status = _sessions[key.libraryId];
    if (status == null || status.key != key) return;
    _expiry.remove(key.libraryId)?.cancel();
    _sessions.remove(key.libraryId);
    if (status.phase == SyncPlanPhase.generating ||
        status.phase == SyncPlanPhase.ready) {
      release(key);
    }
    _changes.add(_snapshot);
  }

  @override
  void invalidate(String? libraryId) {
    for (final status in _snapshot) {
      if (libraryId == null || status.key.libraryId == libraryId) {
        discard(status.key);
      }
    }
  }

  void dispose() {
    invalidate(null);
    unawaited(_changes.close());
  }
}
