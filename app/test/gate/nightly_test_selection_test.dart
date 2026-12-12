import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final source = File('../.github/workflows/nightly.yml').readAsStringSync();

  List<String> violations(String source) {
    final workflow = loadYaml(source) as YamlMap;
    final jobs = workflow['jobs'] as YamlMap;
    final runs = <(String, String)>[];
    for (final job in jobs.entries) {
      for (final step in (job.value as YamlMap)['steps'] as YamlList) {
        final command = (step as YamlMap)['run'];
        if (command is String &&
            RegExp(r'\bflutter\s+test\b').hasMatch(command)) {
          runs.add((job.key as String, command.trim()));
        }
      }
    }
    if (runs.length != 1 ||
        runs.single != ('nightly-dart-coverage', 'flutter test --coverage')) {
      return ['Nightly must select the full Dart suite once with coverage'];
    }
    final steps =
        (jobs['nightly-dart-coverage'] as YamlMap)['steps'] as YamlList;
    final testStep = steps.cast<YamlMap>().singleWhere(
      (step) => step['run'] == 'flutter test --coverage',
    );
    return [
      if (testStep['working-directory'] != 'app')
        'The full test command must run from app',
      if (!steps.cast<YamlMap>().any(
        (step) =>
            step['uses'] is String &&
            (step['uses'] as String).startsWith('actions/upload-artifact@') &&
            (step['with'] as YamlMap?)?['path'] == 'app/coverage/lcov.info',
      ))
        'Dart coverage must be uploaded',
      if (!steps.cast<YamlMap>().any(
        (step) =>
            step['run'] is String &&
            (step['run'] as String).contains('coverage/lcov.info') &&
            (step['run'] as String).contains('GITHUB_STEP_SUMMARY'),
      ))
        'Dart coverage must be summarized',
    ];
  }

  test('Nightly selects all Dart tests once and retains coverage evidence', () {
    expect(violations(source), isEmpty);
  });

  for (final command in [
    'flutter test test/ui --coverage',
    'flutter test',
    'flutter test --coverage --name smoke',
  ]) {
    test('rejects a narrowed or non-coverage test command: $command', () {
      expect(
        violations(source.replaceFirst('flutter test --coverage', command)),
        isNotEmpty,
      );
    });
  }

  test('rejects a second direct Flutter test invocation', () {
    expect(
      violations(
        source.replaceFirst(
          'run: flutter test --coverage',
          'run: flutter test --coverage\n'
              '      - name: Duplicate UI run\n'
              '        run: flutter test test/ui',
        ),
      ),
      isNotEmpty,
    );
  });

  test('rejects a wrong working directory or missing coverage artifact', () {
    expect(
      violations(
        source.replaceAll('working-directory: app', 'working-directory: core'),
      ),
      isNotEmpty,
    );
    expect(
      violations(
        source.replaceAll('path: app/coverage/lcov.info', 'path: missing'),
      ),
      isNotEmpty,
    );
  });
}
