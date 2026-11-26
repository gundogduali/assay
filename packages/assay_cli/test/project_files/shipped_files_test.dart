/// The files an app ships, as `secret_in_shipped_file` reads them: the
/// pubspec, every declared asset with its variants, and the dot files of a
/// declared directory, which Flutter's tool bundles as well.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/temporary_project.dart';

void main() {
  group('the shipped files', () {
    test('are the pubspec and every declared asset, with its variants, each '
        'with its size, in the order of their paths', () async {
      final shipped = await _shippedIn({
        'pubspec.yaml': _declaring(['assets/', 'config/keys.json']),
        'assets/logo.png': '1',
        'assets/2.0x/logo.png': '22',
        'assets/notes.txt': '333',
        'config/keys.json': '{}',
        'config/other.json': '{}',
      });

      expect(_described(shipped), [
        'assets/2.0x/logo.png 2',
        'assets/logo.png 1',
        'assets/notes.txt 3',
        'config/keys.json 2',
        'pubspec.yaml 83',
      ]);
    });

    test('hold the dot files of a declared directory, which the asset '
        'inventory leaves out, and none of a directory below it nor of a '
        'directory not declared', () async {
      final shipped = await _shippedIn({
        'pubspec.yaml': _declaring(['assets/config/']),
        'assets/config/.env': 'A=1\n',
        'assets/config/.env.production': 'A=2\n',
        'assets/config/settings.json': '{}',
        'assets/config/deeper/.env': 'A=3\n',
        'assets/env/.env': 'A=4\n',
        '.env': 'A=5\n',
      });

      expect(
        [for (final file in shipped) file.path],
        [
          'assets/config/.env',
          'assets/config/.env.production',
          'assets/config/settings.json',
          'pubspec.yaml',
        ],
      );
    });

    test('hold a dot file that a file entry names, as the asset inventory '
        'does', () async {
      final shipped = await _shippedIn({
        'pubspec.yaml': _declaring(['.env']),
        '.env': 'A=1\n',
      });

      expect([for (final file in shipped) file.path], ['.env', 'pubspec.yaml']);
    });

    test(
      'hold an asset declared for some flavors or platforms only, as '
      'shipped by every build: a secret one build ships is shipped',
      () async {
        final shipped = await _shippedIn({
          'pubspec.yaml':
              'name: app\n'
              'flutter:\n'
              '  assets:\n'
              '    - path: assets/paid/\n'
              '      flavors: [paid]\n'
              '    - path: assets/web/.env\n'
              '      platforms: [web]\n',
          'assets/paid/.env': 'A=1\n',
          'assets/web/.env': 'A=2\n',
        });

        expect(
          [for (final file in shipped) file.path],
          ['assets/paid/.env', 'assets/web/.env', 'pubspec.yaml'],
        );
      },
    );

    test('are none in a project with no pubspec', () async {
      final shipped = await _shippedIn({'assets/.env': 'A=1\n'});

      expect(shipped, isEmpty);
    });
  });
}

/// The pubspec of an application that declares [entries] under
/// `flutter: assets:`.
String _declaring(List<String> entries) => [
  'name: app',
  'publish_to: none',
  'flutter:',
  '  assets:',
  for (final entry in entries) '    - $entry',
  '',
].join('\n');

/// The shipped files of a project made of [files].
Future<List<ShippedFile>> _shippedIn(Map<String, String> files) async {
  final project = Project(await temporaryProject(files));
  addTearDown(project.dispose);
  return ShippedFiles.of(project);
}

/// Each of [shipped] as its path and its size.
List<String> _described(List<ShippedFile> shipped) => [
  for (final file in shipped) '${file.path} ${file.size}',
];
