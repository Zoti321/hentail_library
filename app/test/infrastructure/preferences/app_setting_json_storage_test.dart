import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/infrastructure/preferences/app_setting_json_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'a failed edit releases the queue without persisting partial changes',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        kAppSettingAggregateJsonStorageKey: jsonEncode(<String, Object>{
          'kept': true,
        }),
      });
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final release = Completer<void>();
      final failure = AppSettingJsonStorage.update(prefs, (aggregate) async {
        aggregate['partial'] = true;
        await release.future;
        throw StateError('failed migration');
      });
      final observed = expectLater(failure, throwsStateError);
      final next = AppSettingJsonStorage.update(prefs, (aggregate) async {
        expect(aggregate, <String, Object>{'kept': true});
        aggregate['saved'] = true;
      });
      release.complete();

      await observed;
      await next;

      expect(
        jsonDecode(prefs.getString(kAppSettingAggregateJsonStorageKey)!),
        <String, Object>{'kept': true, 'saved': true},
      );
    },
  );
}
