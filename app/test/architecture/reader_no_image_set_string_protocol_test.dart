import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

bool _usesImageSetPrefix(String source) {
  bool contains(AstNode node) {
    if (node is MethodInvocation &&
        node.methodName.name == 'startsWith' &&
        node.argumentList.arguments.isNotEmpty) {
      var prefix = node.argumentList.arguments.first;
      while (prefix is ParenthesizedExpression) {
        prefix = prefix.expression;
      }
      if (prefix is StringLiteral && prefix.stringValue == 'image_set:') {
        return true;
      }
    }
    return node.childEntities.whereType<AstNode>().any(contains);
  }

  return contains(parseString(content: source).unit);
}

/// ADR-0061: business code must not branch on `image_set:` session-key prefixes.
void main() {
  test('reader lib avoids startsWith(image_set:) business protocol', () {
    final Directory root = Directory(p.join('lib', 'features', 'reader'));
    expect(root.existsSync(), isTrue);
    final List<String> offenders = <String>[];
    for (final FileSystemEntity entity in root.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) {
        continue;
      }
      if (entity.path.contains('.g.dart') ||
          entity.path.contains('.freezed.dart')) {
        continue;
      }
      final String source = entity.readAsStringSync();
      if (_usesImageSetPrefix(source)) {
        offenders.add(p.normalize(entity.path));
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('prefix guard covers formatting, raw and adjacent literals', () {
    for (final expression in [
      "key.startsWith('image_set:')",
      'key.startsWith("image_set:")',
      "key.startsWith(\n 'image_set:'\n )",
      "key.startsWith(/* prefix */ r'image_set:')",
      "key.startsWith('image_' 'set:', 0)",
      "key?.startsWith(('image_set:'))",
      "key..startsWith('image_set:')",
    ]) {
      expect(
        _usesImageSetPrefix('void check() { $expression; }'),
        isTrue,
        reason: expression,
      );
    }
  });

  test('prefix guard ignores comments, sample strings and other prefixes', () {
    expect(
      _usesImageSetPrefix('''
// key.startsWith('image_set:');
/* key.startsWith('image_set:'); */
const sample = "key.startsWith('image_set:')";
void check() {
  key.startsWith('image_set_other:');
  key.otherStartsWith('image_set:');
}
'''),
      isFalse,
    );
  });
}
