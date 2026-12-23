import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/library_browse/infrastructure/library_browse_preferences_repository_impl.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:hentai_library/shared/domain/models/value_objects/page_request.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/fakes/author_repository_test_fakes.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  const repository = LibraryBrowsePreferencesRepositoryImpl(
    authors: EmptyAuthorRepository(),
  );
  final disk = <String, Object>{};
  String? reject;

  setUp(() {
    SharedPreferences.resetStatic();
    disk.clear();
    reject = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'getAll') return disk;
      if (call.method == reject) return false;
      final args = call.arguments as Map<Object?, Object?>;
      final key = args['key']! as String;
      if (call.method == 'remove') {
        disk.remove(key);
      } else {
        disk[key] = args['value']!;
      }
      return true;
    });
  });

  for (final restart in [false, true]) {
    test(
      'retry writes failed destinations only for original Libraries (restart: $restart)',
      () async {
        disk['flutter.library_page_size_comics'] = 100;
        reject = 'setInt';
        await expectLater(repository.migrateLegacy(['a']), throwsStateError);
        reject = null;
        if (restart) SharedPreferences.resetStatic();
        await repository.migrateLegacy(['a', 'new']);
        await (await SharedPreferences.getInstance()).reload();
        expect((await repository.loadPageSizes('a')).comics, 100);
        expect(
          (await repository.loadPageSizes('new')).comics,
          kDefaultPageSize,
        );
      },
    );
  }

  test('platform rejection of scoped writes and deletes propagates', () async {
    reject = 'setInt';
    await expectLater(
      repository.savePageSize('a', LibraryDisplayTarget.comics, 100),
      throwsStateError,
    );
    reject = 'remove';
    await repository.savePageSize('a', LibraryDisplayTarget.comics, 100);
    await expectLater(repository.clearLibrary('a'), throwsStateError);
  });
}
