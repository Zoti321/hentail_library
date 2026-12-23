import 'dart:async';
import 'dart:convert';

import 'package:hentai_library/features/home/domain/home_alert_dismissal.dart';
import 'package:hentai_library/features/home/domain/home_alert_dismiss_repository.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _kHomeAlertDismissedKey = 'home_alert_dismissed';

class HomeAlertDismissRepositoryImpl implements HomeAlertDismissRepository {
  const HomeAlertDismissRepositoryImpl();

  // All alerts share one preferences key. Serialize read-modify-write operations
  // (including sync clears) and never expose the platform's speculative cache.
  static Future<void>? _pending;
  static bool _needsReload = false;

  Future<T> _serialized<T>(
    FutureOr<T> Function(SharedPreferences) operation,
  ) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      if (previous != null) await previous;
      final prefs = await SharedPreferences.getInstance();
      if (_needsReload) {
        await prefs.reload();
        _needsReload = false;
      }
      return await operation(prefs);
    } finally {
      if (identical(_pending, done.future)) _pending = null;
      done.complete();
    }
  }

  @override
  Future<Map<String, HomeAlertDismissEntry>> load() => _serialized(_readMap);

  @override
  Future<void> dismiss(HomeLibraryAlert alert, DateTime dismissedAt) =>
      _update((map) {
        map[alert.dismissKey()] = (
          dismissedAtMs: dismissedAt.millisecondsSinceEpoch,
          fingerprint: alert.dismissFingerprint(),
        );
      });

  @override
  Future<void> clearForLibrary(String libraryId) => _update((map) {
    map.removeWhere((key, _) => key.startsWith('$libraryId:'));
  });

  @override
  Future<void> clearForLibraryKind(
    String libraryId,
    HomeLibraryAlertKind kind,
  ) => _update((map) {
    map.remove('$libraryId:${kind.name}');
  });

  Future<void> _update(
    void Function(Map<String, HomeAlertDismissEntry>) update,
  ) {
    return _serialized((prefs) {
      final map = _readMap(prefs);
      update(map);
      return _writeMap(prefs, map);
    });
  }

  Future<void> _writeMap(
    SharedPreferences prefs,
    Map<String, HomeAlertDismissEntry> map,
  ) async {
    final Map<String, Map<String, Object>> encoded = map.map(
      (String key, HomeAlertDismissEntry entry) =>
          MapEntry<String, Map<String, Object>>(key, <String, Object>{
            'dismissedAtMs': entry.dismissedAtMs,
            'fingerprint': entry.fingerprint,
          }),
    );
    // setString changes the in-memory cache before it confirms persistence.
    _needsReload = true;
    if (!await prefs.setString(_kHomeAlertDismissedKey, jsonEncode(encoded))) {
      throw StateError('Could not persist home alert dismissals');
    }
    _needsReload = false;
  }

  Map<String, HomeAlertDismissEntry> _readMap(SharedPreferences prefs) {
    final String? raw = prefs.getString(_kHomeAlertDismissedKey);
    if (raw == null || raw.isEmpty) {
      return <String, HomeAlertDismissEntry>{};
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return <String, HomeAlertDismissEntry>{};
      }
      return Map<String, HomeAlertDismissEntry>.fromEntries(
        decoded.entries.map((MapEntry<dynamic, dynamic> entry) {
          final Object? value = entry.value;
          if (value is int) {
            return MapEntry<String, HomeAlertDismissEntry>(
              entry.key.toString(),
              (dismissedAtMs: value, fingerprint: ''),
            );
          }
          if (value is Map) {
            return MapEntry<String, HomeAlertDismissEntry>(
              entry.key.toString(),
              (
                dismissedAtMs: value['dismissedAtMs'] is int
                    ? value['dismissedAtMs'] as int
                    : int.tryParse('${value['dismissedAtMs']}') ?? 0,
                fingerprint: '${value['fingerprint'] ?? ''}',
              ),
            );
          }
          return MapEntry<String, HomeAlertDismissEntry>(entry.key.toString(), (
            dismissedAtMs: 0,
            fingerprint: '',
          ));
        }),
      );
    } catch (_) {
      return <String, HomeAlertDismissEntry>{};
    }
  }
}
