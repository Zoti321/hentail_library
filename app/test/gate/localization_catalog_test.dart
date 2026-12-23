import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  Map<String, Object?> messages(String source) {
    final catalog = jsonDecode(source) as Map<String, Object?>;
    return Map.fromEntries(
      catalog.entries.where((entry) => !entry.key.startsWith('@')),
    );
  }

  Set<String> violations(String template, String translation) {
    final expected = messages(template);
    final actual = messages(translation);
    return {
      for (final key in expected.keys)
        if (!actual.containsKey(key)) 'missing:$key',
      for (final entry in actual.entries) ...[
        if (!expected.containsKey(entry.key)) 'extra:${entry.key}',
        if (entry.value is! String) 'non-string:${entry.key}',
      ],
    };
  }

  test(
    'every locale has exactly the template message keys and string values',
    () {
      final options = loadYaml(File('l10n.yaml').readAsStringSync()) as YamlMap;
      final directory = Directory(options['arb-dir'] as String);
      final template = File('${directory.path}/${options['template-arb-file']}')
          .readAsStringSync();
      expect(messages(template), isNotEmpty);
      final catalogs = directory
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.arb'))
          .toList();
      expect(catalogs, isNotEmpty);
      for (final file in catalogs) {
        expect(
          violations(template, file.readAsStringSync()),
          isEmpty,
          reason: file.path,
        );
      }
    },
  );

  test('detects missing and stale translated messages', () {
    expect(violations('{"newMessage":"新"}', '{"oldMessage":"Old"}'), {
      'missing:newMessage',
      'extra:oldMessage',
    });
  });

  test('locale and placeholder metadata do not count as messages', () {
    expect(
      violations(
        '{"hello":"你好 {name}","@hello":{"description":"Greeting"}}',
        '{"@@locale":"en","hello":"Hello {name}"}',
      ),
      isEmpty,
    );
  });

  test('rejects non-string translations even when keys match', () {
    expect(violations('{"hello":"你好"}', '{"hello":null}'), {
      'non-string:hello',
    });
  });
}
