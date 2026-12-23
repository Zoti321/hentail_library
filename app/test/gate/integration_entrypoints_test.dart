import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

bool _initializesIntegrationBinding(String source) {
  final unit = parseString(content: source).unit;
  final imports = unit.directives.whereType<ImportDirective>().where(
    (directive) =>
        directive.uri.stringValue ==
        'package:integration_test/integration_test.dart',
  );
  final targets = {
    for (final directive in imports)
      directive.prefix == null
          ? 'IntegrationTestWidgetsFlutterBinding'
          : '${directive.prefix!.name}.IntegrationTestWidgetsFlutterBinding',
  };
  for (final declaration
      in unit.declarations.whereType<FunctionDeclaration>()) {
    if (declaration.name.lexeme != 'main') continue;
    final body = declaration.functionExpression.body;
    if (body is! BlockFunctionBody) return false;
    final statements = body.block.statements;
    if (statements.isEmpty) return false;
    final first = statements.first;
    if (first is! ExpressionStatement) return false;
    final expression = first.expression;
    return expression is MethodInvocation &&
        expression.methodName.name == 'ensureInitialized' &&
        expression.argumentList.arguments.isEmpty &&
        targets.contains(expression.target?.toSource());
  }
  return false;
}

void main() {
  test(
    'integration entries initialize the binding before registering tests',
    () {
      final entries = Directory('integration_test')
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList();
      expect(entries, isNotEmpty);
      for (final file in entries) {
        expect(p.basename(file.path), endsWith('_test.dart'));
        expect(
          _initializesIntegrationBinding(file.readAsStringSync()),
          isTrue,
          reason: file.path,
        );
      }
    },
  );

  test('accepts direct binding calls and prefixed imports', () {
    for (final prefix in ['', 'integration.']) {
      expect(
        _initializesIntegrationBinding('''
import 'package:integration_test/integration_test.dart'${prefix.isEmpty ? '' : ' as integration'};
void main() {
  ${prefix}IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('flow', (tester) async {});
}
'''),
        isTrue,
      );
    }
    expect(
      _initializesIntegrationBinding('''
import 'package:integration_test/integration_test.dart';
Future<void> main() async {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  await setup();
}
'''),
      isTrue,
    );
  });

  test('rejects absent, late, nested and lookalike binding calls', () {
    for (final body in [
      "// IntegrationTestWidgetsFlutterBinding.ensureInitialized();",
      "const sample = 'IntegrationTestWidgetsFlutterBinding.ensureInitialized()';",
      'testWidgets(); IntegrationTestWidgetsFlutterBinding.ensureInitialized();',
      'if (enabled) { IntegrationTestWidgetsFlutterBinding.ensureInitialized(); }',
      'void helper() { IntegrationTestWidgetsFlutterBinding.ensureInitialized(); }',
      'OtherBinding.ensureInitialized();',
    ]) {
      expect(
        _initializesIntegrationBinding('''
import 'package:integration_test/integration_test.dart';
void main() { $body
}
'''),
        isFalse,
        reason: body,
      );
    }
    expect(
      _initializesIntegrationBinding('''
import 'package:other/integration_test.dart';
void main() { IntegrationTestWidgetsFlutterBinding.ensureInitialized(); }
'''),
      isFalse,
    );
  });
}
