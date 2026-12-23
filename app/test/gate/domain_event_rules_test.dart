import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'lib_layout_scan_helpers.dart';

void main() {
  test('event declarations, publishes and bus wiring follow owner layers', () {
    final libDir = Directory('lib');
    final offenders = <String>[];
    for (final file in dartFilesUnder(libDir)) {
      if (_isGenerated(file.path)) continue;
      final rel = libRelativePosixPath(libDir, file);
      for (final rule in _ruleViolations(rel, file.readAsStringSync())) {
        offenders.add('$rule: $rel');
      }
    }
    expect(offenders..sort(), isEmpty);
  });

  const view = 'features/comic/presentation/views/example.dart';

  test(
    'syntax fixtures reject formatted calls and prefixed/multiple types',
    () {
      for (final source in [
        'void run() { events.publish (event); }',
        'void run() { events.publish\n(event); }',
        'void run() { events?.publish(event); }',
        'void run() { events..publish(event); }',
        'class Wrong extends events.DomainEvent {}',
        'class Wrong implements Other, DomainEventBus {}',
      ]) {
        expect(_ruleViolations(view, source), isNotEmpty, reason: source);
      }
    },
  );

  test('syntax fixtures ignore comments and string contents', () {
    expect(
      _ruleViolations(view, r"""
// events.publish(event); class Wrong extends DomainEvent {}
/* class Wrong implements DomainEventBus {} */
const sample = 'domainEventBusProvider events.publish(event)';
"""),
      isEmpty,
    );
  });

  test('event subclasses remain in the event vocabulary', () {
    for (final source in [
      'final class E extends DomainEvent {}',
      'class E implements Other, events.DomainEvent {}',
      'class E = Base with M implements events.DomainEvent;',
    ]) {
      expect(_ruleViolations(view, source), contains('E1'));
      expect(
        _ruleViolations('shared/domain/events/new_event.dart', source),
        isEmpty,
      );
    }
  });

  test('publisher and bus implementation locations are checked separately', () {
    const publisher =
        'class P implements Other, events.DomainEventPublisher {}';
    const bus = 'class B implements Other, events.DomainEventBus {}';
    expect(_ruleViolations(view, publisher), contains('E4'));
    expect(_ruleViolations(view, bus), contains('E4'));
    expect(
      _ruleViolations('shared/domain/events/domain_event_bus.dart', publisher),
      isEmpty,
    );
    expect(
      _ruleViolations('infrastructure/events/stream_bus.dart', bus),
      isEmpty,
    );
    expect(
      _ruleViolations('infrastructure/other_bus.dart', bus),
      contains('E4'),
    );
  });

  test(
    'publish is allowed only in actual application or infrastructure layers',
    () {
      const source = 'void run() { events.publish (event); }';
      for (final rel in [
        'features/comic/application/save.dart',
        'features/comic/infrastructure/save.dart',
        'infrastructure/events/stream_bus.dart',
        'shared/domain/events/domain_event_bus.dart',
      ]) {
        expect(_ruleViolations(rel, source), isEmpty, reason: rel);
      }
      for (final rel in [
        view,
        'features/comic/domain/save.dart',
        'features/comic/presentation/application/save.dart',
        'features/comic/presentation/views/infrastructure/save.dart',
      ]) {
        expect(_ruleViolations(rel, source), contains('E2'), reason: rel);
      }
    },
  );

  test('bus provider declarations and accesses require composition locations', () {
    for (final source in [
      'final bus = ref.read(domainEventBusProvider);',
      'final bus = ref.read(events.domainEventBusProvider);',
      'final domainEventBusProvider = makeBus();',
    ]) {
      expect(_ruleViolations(view, source), contains('E5'));
      for (final rel in [
        'composition/overrides/events.dart',
        'shared/presentation/providers/events.dart',
        'features/comic/presentation/providers/events.dart',
      ]) {
        expect(_ruleViolations(rel, source), isEmpty, reason: rel);
      }
      expect(
        _ruleViolations(
          'features/comic/presentation/views/presentation/providers/fake.dart',
          source,
        ),
        contains('E5'),
      );
    }
  });
}

// This is an unresolved AST convention check. Aliased types, method tear-offs
// and dynamically obtained publishers need semantic review; names alone cannot
// prove that a publish follows a successful database commit.
Set<String> _ruleViolations(String rel, String source) {
  final result = <String>{};
  final unit = parseString(content: source).unit;
  for (final node in _nodes(unit)) {
    if (node is ExtendsClause &&
        _typeName(node.superclass) == 'DomainEvent' &&
        !_isEventDir(rel)) {
      result.add('E1');
    }
    if (node is ImplementsClause) {
      for (final type in node.interfaces) {
        final name = _typeName(type);
        if (name == 'DomainEvent' && !_isEventDir(rel)) result.add('E1');
        if ((name == 'DomainEventPublisher' &&
                rel != 'shared/domain/events/domain_event_bus.dart') ||
            (name == 'DomainEventBus' &&
                !rel.startsWith('infrastructure/events/'))) {
          result.add('E4');
        }
      }
    }
    if (node is MethodInvocation &&
        node.methodName.name == 'publish' &&
        !_isPublishLayer(rel)) {
      result.add('E2');
    }
    final usesBus =
        (node is SimpleIdentifier && node.name == 'domainEventBusProvider') ||
        (node is VariableDeclaration &&
            node.name.lexeme == 'domainEventBusProvider');
    if (usesBus && !_isDiComposition(rel)) result.add('E5');
  }
  return result;
}

Iterable<AstNode> _nodes(AstNode node) sync* {
  yield node;
  for (final child in node.childEntities.whereType<AstNode>()) {
    yield* _nodes(child);
  }
}

String _typeName(NamedType type) =>
    type.toSource().split('<').first.split('.').last.trim();

bool _isEventDir(String rel) => rel.startsWith('shared/domain/events/');

bool _isOwnerLayer(String rel, String layer) {
  final parts = rel.split('/');
  return parts.length >= 4 && parts[0] == 'features' && parts[2] == layer;
}

bool _isPublishLayer(String rel) =>
    _isOwnerLayer(rel, 'application') ||
    _isOwnerLayer(rel, 'infrastructure') ||
    rel.startsWith('infrastructure/') ||
    _isEventDir(rel);

bool _isDiComposition(String rel) {
  final parts = rel.split('/');
  return rel.startsWith('composition/') ||
      rel.startsWith('shared/presentation/providers/') ||
      (parts.length >= 5 &&
          _isOwnerLayer(rel, 'presentation') &&
          parts[3] == 'providers');
}

bool _isGenerated(String path) {
  final name = p.basename(path);
  return name.endsWith('.g.dart') ||
      name.endsWith('.freezed.dart') ||
      name.startsWith('frb_generated');
}
