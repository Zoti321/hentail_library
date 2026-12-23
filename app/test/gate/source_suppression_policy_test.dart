import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:test/test.dart';

import 'lib_layout_scan_helpers.dart';

void main() {
  List<String> broadSuppressions(String source) {
    final unit = parseString(content: source).unit;
    final result = <String>[];
    final directive = RegExp(r'^//\s*ignore_for_file:\s*(.*)$');
    var token = unit.beginToken;
    while (true) {
      Token? comment = token.precedingComments;
      while (comment != null) {
        final match = directive.firstMatch(comment.lexeme.trim());
        if (match != null) {
          for (final code in match.group(1)!.split(',')) {
            final name = code.trim();
            if (name == 'type=lint' || name.startsWith('riverpod_lint/')) {
              result.add(name);
            }
          }
        }
        comment = comment.next;
      }
      if (token.isEof) break;
      token = token.next!;
    }
    return result;
  }

  test(
    'handwritten code has no blanket lint or file-wide Riverpod escapes',
    () {
      final offenders = <String>[];
      for (final directory in ['lib', 'test']) {
        for (final file in dartFilesUnder(Directory(directory))) {
          final path = libRelativePosixPath(Directory(directory), file);
          // These outputs are recreated by FRB, build_runner or gen-l10n.
          if (path.startsWith('src/rust/') ||
              path.startsWith('l10n/app_localizations') ||
              path.endsWith('.g.dart') ||
              path.endsWith('.freezed.dart') ||
              path.endsWith('.tailor.dart')) {
            continue;
          }
          for (final code in broadSuppressions(file.readAsStringSync())) {
            offenders.add('$directory/$path: $code');
          }
        }
      }
      expect(offenders, isEmpty);
    },
  );

  test('detects file-wide escapes including directives at end of file', () {
    expect(
      broadSuppressions('''
        // ignore_for_file: type=lint, unused_import
        void main() {}
        // ignore_for_file: riverpod_lint/missing_provider_scope
      '''),
      ['type=lint', 'riverpod_lint/missing_provider_scope'],
    );
  });

  test('permits local exceptions and ignores directive-like string data', () {
    expect(
      broadSuppressions('''
        const example = "// ignore_for_file: type=lint";
        // ignore: riverpod_lint/missing_provider_scope
        void main() {}
        /* // ignore_for_file: type=lint */
      '''),
      isEmpty,
    );
  });
}
