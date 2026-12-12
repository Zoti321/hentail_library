import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'lib_layout_scan_helpers.dart';

void main() {
  // DCL exempts names globally; pin each reviewed exception to its declaration.
  const owners = {
    'buildSharedComicDetailPage': 'features/bootstrap/presentation/views/routing/shared_content_routes.dart',
    'buildSharedSeriesDetailPage': 'features/bootstrap/presentation/views/routing/shared_content_routes.dart',
    'buildSeriesCoverSlot':
        'features/comic/presentation/widgets/series_slot_builders.dart',
    'buildSeriesMemberCoverSlot':
        'features/comic/presentation/widgets/series_slot_builders.dart',
    'buildSeriesMemberCardSlot':
        'features/comic/presentation/widgets/series_slot_builders.dart',
    'labSettingsSectionsFor':
        'features/app_settings/presentation/lab/lab_settings_sections.dart',
    'labMockSectionsForCategory': 'features/app_settings/presentation/patterns/settings/settings_detail_panes.dart',
    'comicSmartFacetSettingsTiles': 'features/comic/presentation/settings/comic_smart_facet_settings_sections.dart',
    'homeProbeHintsSettingsTiles':
        'features/home/presentation/settings/home_probe_settings_sections.dart',
    'libraryBrowseInterfaceSettingsSections': 'features/library_browse/presentation/browse/settings/library_browse_shell_settings_sections.dart',
    'libraryBrowsePreferRootSeriesTiles': 'features/library_browse/presentation/browse/settings/library_browse_shell_settings_sections.dart',
    'libraryBrowseHealthyModeTiles': 'features/library_browse/presentation/browse/settings/library_browse_shell_settings_sections.dart',
    '_settingsSections':
        'features/bootstrap/presentation/views/routing/app_router.dart',
    'settingsSectionsFor': 'features/app_settings/presentation/views/settings_page/settings_sections.dart',
    'readerSettingsSections': 'features/reader/presentation/shell/settings/reading_settings_sections.dart',
    '_catalogBodySlivers': 'features/library_browse/presentation/browse/views/library/library_catalog_content.dart',
    'libraryAdminShellFeedbackBelowTitleBar':
        'composition/modules/library_admin/app_shell_slot.dart',
  };

  Iterable<String> declarations(AstNode node) sync* {
    if (node is FunctionDeclaration) {
      yield node.name.lexeme;
    } else if (node is MethodDeclaration) {
      yield node.name.lexeme;
    }
    for (final child in node.childEntities.whereType<AstNode>()) {
      yield* declarations(child);
    }
  }

  List<String> occurrences(Map<String, String> sources, Set<String> names) => [
    for (final entry in sources.entries)
      for (final name in declarations(parseString(content: entry.value).unit))
        if (names.contains(name)) '${entry.key}#$name',
  ];

  test(
    'configured widget-factory exceptions have one reviewed declaration',
    () {
      final options =
          loadYaml(File('analysis_options.yaml').readAsStringSync()) as YamlMap;
      final rules =
          (options['dart_code_linter'] as YamlMap)['rules'] as YamlList;
      final rule =
          rules.whereType<YamlMap>().singleWhere(
                (entry) => entry.containsKey('avoid-returning-widgets'),
              )['avoid-returning-widgets']
              as YamlMap;
      final names = (rule['ignored-names'] as YamlList).cast<String>().toSet();
      expect(names.difference(owners.keys.toSet()), isEmpty);
      final sources = {
        for (final file in dartFilesUnder(Directory('lib')))
          libRelativePosixPath(Directory('lib'), file): file.readAsStringSync(),
      };
      expect(
        occurrences(sources, names),
        unorderedEquals([for (final name in names) '${owners[name]}#$name']),
      );
    },
  );

  test(
    'AST scan distinguishes declarations from comments, calls and strings',
    () {
      expect(
        occurrences(
          {
            'example.dart': '''
        // Widget allowed() => Text('comment');
        const sample = 'allowed()';
        void run() { allowed(); }
        Widget allowed() => Text('real');
      ''',
          },
          {'allowed'},
        ),
        ['example.dart#allowed'],
      );
    },
  );

  test(
    'detects reused names including private methods and local functions',
    () {
      expect(
        occurrences(
          {
            'other.dart': '''
        class Other {
          Widget _allowed() => Text('method');
          void run() { Widget _allowed() => Text('local'); }
        }
      ''',
          },
          {'_allowed'},
        ),
        ['other.dart#_allowed', 'other.dart#_allowed'],
      );
    },
  );
}
