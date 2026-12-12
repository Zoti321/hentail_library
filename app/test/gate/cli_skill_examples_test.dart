import 'dart:io';

import 'package:cli_util/cli_util.dart' as cli_util;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  Future<ProcessResult> runExample(String name, List<String> args) {
    final dart = cli_util.dartExecutable;
    expect(dart, isNotNull, reason: 'CLI example probes require a Dart SDK');
    return Process.run(dart!, [
      '--packages=${p.absolute('.dart_tool', 'package_config.json')}',
      p.join(
        '..',
        '.cursor',
        'skills',
        'dart-build-cli-app',
        'examples',
        '$name.dart',
      ),
      ...args,
    ]);
  }

  for (final example in ['single_command_tool', 'multi_command_runner']) {
    final command = example == 'single_command_tool' ? <String>[] : ['process'];

    test('$example sends explicit help only to stdout', () async {
      final result = await runExample(example, ['--help']);
      expect(result.exitCode, 0);
      expect(result.stdout, contains('Usage:'));
      expect(result.stderr, isEmpty);
    });

    test(
      '$example sends usage failures only to stderr with status 64',
      () async {
        for (final args in [
          command,
          [...command, '--unknown'],
        ]) {
          final result = await runExample(example, args);
          expect(result.exitCode, 64, reason: '${result.stderr}');
          expect(result.stdout, isEmpty);
          expect(result.stderr, contains('--input'));
        }
      },
    );

    test(
      '$example preserves a spaced input argument and exits successfully',
      () async {
        final result = await runExample(example, [
          ...command,
          '--input',
          'folder with spaces/input.txt',
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(
          result.stdout,
          contains('Processing folder with spaces/input.txt'),
        );
        expect(result.stderr, isEmpty);
      },
    );
  }

  test('multi-command version does not require a subcommand', () async {
    final result = await runExample('multi_command_runner', ['--version']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains('tool version 1.0.0'));
    expect(result.stderr, isEmpty);
  });
}
