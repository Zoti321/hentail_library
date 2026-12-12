import 'package:file/memory.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../../.cursor/skills/dart-use-path-package/examples/cross_platform_paths.dart'
    as examples;
import '../../../.cursor/skills/dart-use-path-package/examples/file_system_context.dart'
    as filesystem_examples;

void main() {
  test('generator paths resolve from the script URI rather than the cwd', () {
    for (final script in [
      Uri.parse('file:///workspace/tool/ffigen.dart'),
      Uri.parse('file:///C:/workspace%20name/tool/ffigen.dart'),
    ]) {
      final root = script.resolve('../');
      expect(
        root.resolve('third_party/library.h').path,
        endsWith('/third_party/library.h'),
      );
      expect(
        root.resolve('lib/src/bindings.g.dart').path,
        endsWith('/lib/src/bindings.g.dart'),
      );
      expect(
        root.resolve('third_party/library.h').path,
        isNot(contains('/tool/third_party/')),
      );
    }
  });

  test('asset keys reject paths outside the project in either path style', () {
    for (final context in [p.posix, p.windows]) {
      final root = context.style == p.Style.windows
          ? r'C:\project'
          : '/project';
      for (final suffix in [
        ['assets', 'icon.png'],
        ['images', 'icon.png'],
      ]) {
        final file = context.joinAll([root, ...suffix]);
        expect(
          examples.computeWebAssetKey(file, root, pathContext: context),
          suffix.first == 'assets'
              ? 'assets/icon.png'
              : 'assets/images/icon.png',
        );
      }
      for (final file in [
        root,
        context.join(root, '..', 'secret.png'),
        context.join('${root}ed', 'secret.png'),
      ]) {
        expect(
          () => examples.computeWebAssetKey(file, root, pathContext: context),
          throwsArgumentError,
          reason: file,
        );
      }
    }
  });

  test('canonicalization is lexical and does not resolve symbolic links', () {
    final fs = MemoryFileSystem();
    fs.directory('/root/real').createSync(recursive: true);
    fs.file('/root/real/data').writeAsStringSync('same file');
    fs.link('/root/alias').createSync('/root/real');
    expect(
      fs.path.canonicalize('/root/alias/data'),
      isNot(fs.path.canonicalize('/root/real/data')),
    );
    expect(
      fs.file('/root/alias/data').resolveSymbolicLinksSync(),
      fs.file('/root/real/data').resolveSymbolicLinksSync(),
    );
  });

  test('directory examples use the filesystem path style', () {
    for (final style in [FileSystemStyle.posix, FileSystemStyle.windows]) {
      final fs = MemoryFileSystem(style: style);
      final root = fs.directory(
        style == FileSystemStyle.windows ? r'C:\project' : '/project',
      )..createSync();
      fs.directory(fs.path.join(root.path, 'child')).createSync();
      fs.file(fs.path.join(root.path, 'file')).createSync();
      expect(filesystem_examples.listSubdirectoryNames(root), ['child']);
    }
  });
}
