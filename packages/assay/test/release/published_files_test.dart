import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/ignore_rules.dart';
import '../../../../tool/release/published_files.dart';

void main() {
  group('the rules of an ignore file', () {
    bool ignores(String rules, String path, {bool isDirectory = false}) {
      var ignored = false;
      for (final rule in ignoreRulesOf(rules, ignoreCase: false)) {
        if (rule.matches(path, isDirectory: isDirectory)) {
          ignored = !rule.takesBack;
        }
      }
      return ignored;
    }

    test('match a name at any depth where the pattern has no slash, and '
        'from the directory of the file where it has one', () {
      expect(ignores('*.g.dart', 'lib/src/model.g.dart'), isTrue);
      expect(ignores('*.g.dart', 'lib/src/model.dart'), isFalse);
      expect(ignores('/test/', 'test', isDirectory: true), isTrue);
      expect(ignores('/test/', 'lib/test', isDirectory: true), isFalse);
      expect(ignores('lib/*.yaml', 'lib/core.yaml'), isTrue);
      expect(ignores('lib/*.yaml', 'lib/src/core.yaml'), isFalse);
    });

    test('read `**` as any number of directories, a trailing slash as '
        'directories only, `!` as taking back and `#` as a comment', () {
      const rules = 'test/fixtures/**/pubspec.lock\n';
      expect(ignores(rules, 'test/fixtures/pubspec.lock'), isTrue);
      expect(ignores(rules, 'test/fixtures/a/b/pubspec.lock'), isTrue);
      expect(ignores(rules, 'test/pubspec.lock'), isFalse);
      expect(ignores('build/', 'build'), isFalse);
      expect(ignores('build/', 'build', isDirectory: true), isTrue);
      expect(ignores('*.yaml\n!keep.yaml\n', 'keep.yaml'), isFalse);
      expect(ignores('# *.yaml\n', 'a.yaml'), isFalse);
      expect(ignores('[ab].txt\n', 'b.txt'), isTrue);
      expect(ignores('[!ab].txt\n', 'b.txt'), isFalse);
    });

    test('match in either case only where asked to', () {
      final caseless = ignoreRulesOf('README.md', ignoreCase: true).single;
      final exact = ignoreRulesOf('README.md', ignoreCase: false).single;

      expect(caseless.matches('readme.md', isDirectory: false), isTrue);
      expect(exact.matches('readme.md', isDirectory: false), isFalse);
    });
  });

  group('the files a package would publish', () {
    late Directory repository;
    String package() => p.join(repository.path, 'packages', 'example');

    setUp(() {
      repository = Directory.systemTemp.createTempSync('assay_published_');
      Directory(p.join(repository.path, '.git')).createSync();
      _write(repository.path, {
        '.gitignore': '.dart_tool/\npackages/example/test/fixtures/**/*.lock\n',
        'packages/example/pubspec.yaml': 'name: example\n',
        'packages/example/pubspec.lock': '',
        'packages/example/pubspec_overrides.yaml': '',
        'packages/example/LICENSE': '',
        'packages/example/.htaccess': '',
        'packages/example/.hidden/file.txt': '',
        'packages/example/.dart_tool/state.json': '',
        'packages/example/lib/example.dart': '',
        'packages/example/lib/.secret.dart': '',
        'packages/example/lib/src/pubspec_overrides.yaml': '',
        'packages/example/test/example_test.dart': '',
        'packages/example/test/fixtures/project/pubspec.lock': '',
        'packages/example/test/fixtures/project/pubspec.yaml': '',
      });
    });

    tearDown(() => repository.deleteSync(recursive: true));

    test('are every file below the package but hidden ones, the lockfile, '
        'the overrides at its root and what the ignore files of the '
        'repository above it ignore', () {
      expect(publishedFiles(package(), ignoreCase: false), [
        '.htaccess',
        'LICENSE',
        'lib/example.dart',
        'lib/src/pubspec_overrides.yaml',
        'pubspec.yaml',
        'test/example_test.dart',
        'test/fixtures/project/pubspec.yaml',
      ]);
    });

    test('leave out what a .pubignore of the package ignores, which takes '
        'the place of its .gitignore', () {
      _write(repository.path, {
        'packages/example/.gitignore': 'lib/\n',
        'packages/example/.pubignore': '/test/\n',
      });

      expect(publishedFiles(package(), ignoreCase: false), [
        '.htaccess',
        'LICENSE',
        'lib/example.dart',
        'lib/src/pubspec_overrides.yaml',
        'pubspec.yaml',
      ]);
    });

    test('leave out what the .gitignore of a directory inside the package '
        'ignores, and look into no directory that is ignored', () {
      _write(repository.path, {
        'packages/example/lib/.gitignore': 'src/\n',
        'packages/example/.gitignore': 'test/\n!test/example_test.dart\n',
      });

      expect(publishedFiles(package(), ignoreCase: false), [
        '.htaccess',
        'LICENSE',
        'lib/example.dart',
        'pubspec.yaml',
      ]);
    });

    test('look into a link to a directory as into the directory, and stop '
        'on a link that leads nowhere unless it is ignored', () {
      _write(repository.path, {'shared/data.json': ''});
      final example = p.join(repository.path, 'packages', 'example');
      Link(
        p.join(example, 'lib', 'shared'),
      ).createSync(p.join(repository.path, 'shared'));
      Directory(p.join(example, 'test')).deleteSync(recursive: true);

      expect(publishedFiles(package(), ignoreCase: false), [
        '.htaccess',
        'LICENSE',
        'lib/example.dart',
        'lib/shared/data.json',
        'lib/src/pubspec_overrides.yaml',
        'pubspec.yaml',
      ]);

      Link(
        p.join(example, 'lib', 'gone'),
      ).createSync(p.join(repository.path, 'gone'));
      expect(
        () => publishedFiles(package(), ignoreCase: false),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('lib/gone leads nowhere'),
          ),
        ),
      );

      _write(repository.path, {'packages/example/.pubignore': 'gone\n'});
      expect(publishedFiles(package(), ignoreCase: false), isNotEmpty);
    }, testOn: '!windows');
  });
}

/// Writes each file of [files], by its path below [root] with forward
/// slashes, with its content.
void _write(String root, Map<String, String> files) {
  for (final MapEntry(key: path, value: content) in files.entries) {
    File(p.joinAll([root, ...p.posix.split(path)]))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }
}
