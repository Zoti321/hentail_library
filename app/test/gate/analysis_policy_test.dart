import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  Set<String> violations(String source) {
    final options = loadYaml(source) as YamlMap;
    final analyzer = options['analyzer'] as YamlMap;
    final language = analyzer['language'] as YamlMap;
    final lints = (options['linter'] as YamlMap)['rules'] as YamlMap;
    final dcl = options['dart_code_linter'] as YamlMap;
    final result = <String>{};
    if (options['include'] != 'package:flutter_lints/flutter.yaml') {
      result.add('flutter-lints');
    }
    for (final rule in [
      'strict-casts',
      'strict-inference',
      'strict-raw-types',
    ]) {
      if (language[rule] != true) {
        result.add(rule);
      }
    }
    for (final rule in ['unawaited_futures', 'discarded_futures']) {
      if (lints[rule] != true) {
        result.add(rule);
      }
    }
    final errors = analyzer['errors'];
    for (final rule in [
      'unawaited_futures',
      'discarded_futures',
      'use_build_context_synchronously',
      'deprecated_member_use',
    ]) {
      if (errors is YamlMap &&
          errors[rule] != null &&
          errors[rule] != 'error') {
        result.add('diagnostic:$rule');
      }
      if (lints[rule] == false) {
        result.add('lint:$rule');
      }
    }
    // Exclusions may shrink; production, tests and generated bindings stay typed.
    const permittedExclusions = {
      'rust_builder/**',
      'build/**',
      'android/**',
      'ios/**',
      'windows/**',
      'macos/**',
      'linux/**',
    };
    for (final exclusion in analyzer['exclude'] as YamlList? ?? []) {
      if (!permittedExclusions.contains(exclusion)) {
        result.add('analyzer-exclusion:$exclusion');
      }
    }
    if ((dcl['rules-exclude'] as YamlList? ?? []).isNotEmpty) {
      result.add('dcl-exclusion');
    }
    final plugins = options['plugins'];
    if (plugins is! YamlMap || !plugins.containsKey('riverpod_lint')) {
      result.add('riverpod-plugin');
    }
    for (final node in [plugins, analyzer['plugins']]) {
      if ((node is YamlMap && node.containsKey('dart_code_linter')) ||
          (node is YamlList && node.contains('dart_code_linter'))) {
        result.add('dcl-analyzer-plugin');
      }
    }
    return result;
  }

  final source = File('analysis_options.yaml').readAsStringSync();

  test(
    'analysis configuration preserves strict checks without blanket escapes',
    () {
      expect(violations(source), isEmpty);
    },
  );

  for (final rule in [
    'strict-casts',
    'strict-inference',
    'strict-raw-types',
    'unawaited_futures',
    'discarded_futures',
  ]) {
    test('rejects disabling $rule', () {
      expect(
        violations(source.replaceFirst('$rule: true', '$rule: false')),
        contains(rule),
      );
    });
  }

  for (final rule in [
    'use_build_context_synchronously',
    'deprecated_member_use',
    'unawaited_futures',
    'discarded_futures',
  ]) {
    test('rejects global diagnostic suppression: $rule', () {
      expect(
        violations(
          source.replaceFirst(
            'analyzer:',
            'analyzer:\n  errors:\n    $rule: ignore',
          ),
        ),
        contains('diagnostic:$rule'),
      );
    });
  }

  for (final path in ['lib/**', '**/*.g.dart', 'test/**']) {
    test('rejects analyzer exclusion: $path', () {
      expect(
        violations(
          source.replaceFirst('  exclude:', '  exclude:\n    - "$path"'),
        ),
        contains('analyzer-exclusion:$path'),
      );
    });
  }

  test('rejects blanket DCL exclusion', () {
    expect(
      violations(
        source.replaceFirst('rules-exclude: []', 'rules-exclude: ["lib/**"]'),
      ),
      contains('dcl-exclusion'),
    );
  });

  test('DCL runs outside analyzer plugins', () {
    expect(
      violations(
        source.replaceFirst('plugins:', 'plugins:\n  dart_code_linter: 1.0.0'),
      ),
      contains('dcl-analyzer-plugin'),
    );
  });
}
