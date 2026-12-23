import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/home/domain/home_page_read_models.dart';
import 'package:hentai_library/features/home/infrastructure/repositories/home_alert_dismiss_repository_impl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const repository = HomeAlertDismissRepositoryImpl();
  const alert = HomeLibraryAlert(
    libraryId: 'lib-1',
    displayName: 'Library',
    kind: HomeLibraryAlertKind.syncFailed,
    lastErrorMessage: 'offline',
  );

  test(
    'failed platform write does not leak into a concurrent dismissal',
    () async {
      const channel = MethodChannel('plugins.flutter.io/shared_preferences');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final platform = <String, Object>{};
      var writes = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAll') return platform;
        if (call.method == 'setString') {
          if (++writes == 1) return false;
          final args = call.arguments as Map;
          platform[args['key'] as String] = args['value'] as String;
          return true;
        }
        throw UnimplementedError(call.method);
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const second = HomeLibraryAlert(
        libraryId: 'lib-2',
        displayName: 'Other',
        kind: HomeLibraryAlertKind.staleSync,
      );
      final failed = expectLater(
        repository.dismiss(alert, DateTime.now()),
        throwsStateError,
      );
      await repository.dismiss(second, DateTime.now());
      await failed;
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect((await repository.load()).keys, [second.dismissKey()]);
    },
  );
}
