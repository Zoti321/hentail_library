import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../gate/import_boundary_rules.dart';
import '../gate/lib_layout_scan_helpers.dart';

/// Media overview writeback embedding boundary (ADR-0070 / #658).
///
/// `resource_analysis` may embed Resource metadata embedding only through
/// `resource_metadata` public surfaces (`WritebackGateway` / widgets). It must
/// not reach executors, FRB writeback APIs, or non-public module paths.
void main() {
  late Directory libDir;

  setUp(() {
    libDir = Directory(p.join(Directory.current.path, 'lib'));
  });

  test(
    'resource_analysis imports resource_metadata only via public surfaces',
    () {
      final List<String> offenders = <String>[];
      final Directory module = Directory(
        p.join(libDir.path, 'features', 'resource_analysis'),
      );
      for (final File file in dartFilesUnder(module)) {
        final String rel = libRelativePosixPath(libDir, file);
        if (isGeneratedDartFile(rel)) {
          continue;
        }
        for (final Match match in _packageImportRe.allMatches(
          file.readAsStringSync(),
        )) {
          final String uri = match.group(1)!;
          if (!_isResourceMetadataUri(uri)) {
            continue;
          }
          if (!_isPublicResourceMetadataUri(uri)) {
            offenders.add('$rel -> package:hentai_library/$uri');
          }
        }
      }
      offenders.sort();
      expect(
        offenders,
        isEmpty,
        reason:
            'Media overview may only compose resource_metadata public APIs '
            '(ADR-0070). Offenders:\n${offenders.join('\n')}',
      );
    },
  );

  test('resource_analysis does not import writeback FRB APIs', () {
    final List<String> offenders = <String>[];
    final Directory module = Directory(
      p.join(libDir.path, 'features', 'resource_analysis'),
    );
    for (final File file in dartFilesUnder(module)) {
      final String rel = libRelativePosixPath(libDir, file);
      if (isGeneratedDartFile(rel)) {
        continue;
      }
      for (final Match match in _packageImportRe.allMatches(
        file.readAsStringSync(),
      )) {
        final String uri = match.group(1)!;
        if (_isWritebackFrbUri(uri)) {
          offenders.add('$rel -> package:hentai_library/$uri');
        }
      }
    }
    offenders.sort();
    expect(
      offenders,
      isEmpty,
      reason:
          'Writeback execution stays behind WritebackGateway; analysis must '
          'not call resource_metadata FRB directly:\n${offenders.join('\n')}',
    );
  });
}

final RegExp _packageImportRe = RegExp(
  r"^import\s+'package:hentai_library/([^']+)';",
  multiLine: true,
);

bool _isResourceMetadataUri(String uri) =>
    uri == 'features/resource_metadata/public.dart' ||
    uri.startsWith('features/resource_metadata/');

bool _isPublicResourceMetadataUri(String uri) =>
    uri == 'features/resource_metadata/public.dart' ||
    uri.startsWith('features/resource_metadata/public/');

bool _isWritebackFrbUri(String uri) =>
    uri == 'src/rust/api/resource_metadata.dart' ||
    uri.startsWith('src/rust/api/resource_metadata/');
