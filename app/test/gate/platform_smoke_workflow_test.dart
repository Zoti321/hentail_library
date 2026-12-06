import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('Android emulator receives one complete Flutter drive command', () {
    final workflow = loadYaml(
      File('../.github/workflows/watch.yml').readAsStringSync(),
    ) as YamlMap;
    final jobs = workflow['jobs'] as YamlMap;
    final android = jobs['watch-platform-android-pdf'] as YamlMap;
    final steps = android['steps'] as YamlList;
    final emulator = steps.cast<YamlMap>().singleWhere(
      (step) => step['uses'] == 'reactivecircus/android-emulator-runner@v2',
    );
    final inputs = emulator['with'] as YamlMap;
    final script = inputs['script'] as String;

    // The emulator action executes each nonempty line in a separate shell.
    expect(script.trim().split('\n'), hasLength(1));
    expect(script, startsWith('flutter drive '));
    expect(script, contains('--driver=test_driver/integration_test.dart'));
    expect(script, contains('--target='));
    expect(script, contains('-d emulator-5554'));
  });
}
