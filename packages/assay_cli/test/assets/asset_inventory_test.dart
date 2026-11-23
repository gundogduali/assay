/// The asset inventory on small packages on disk: which files a pubspec
/// declares under `flutter: assets:`, with their sizes and their
/// resolution variants.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/temporary_project.dart';

void main() {
  group('the asset inventory', () {
    test('holds the file that a file entry names, with its size', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring(['assets/logo.png']),
        'assets/logo.png': '12345',
        'assets/other.png': '1',
      });

      expect(_described(inventory), ['assets/logo.png 5']);
    });

    test('holds the files lying directly in the directory that an entry '
        'ending with a slash names, and none of a directory below it, nor '
        'one whose name starts with a dot', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring(['assets/icons/']),
        'assets/icons/a.png': '1',
        'assets/icons/b.svg': '22',
        'assets/icons/.gitkeep': '',
        'assets/icons/deeper/c.png': '333',
      });

      expect(_described(inventory), [
        'assets/icons/a.png 1',
        'assets/icons/b.svg 2',
      ]);
    });

    test('reads an entry written as a map by its path', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': '''
name: app
flutter:
  assets:
    - path: assets/data/
      flavors: [staging]
    - path: assets/intro.json
''',
        'assets/data/a.json': '1',
        'assets/intro.json': '22',
      });

      expect(_described(inventory), [
        'assets/data/a.json 1',
        'assets/intro.json 2',
      ]);
    });

    test('records the files of the same name in the resolution directories '
        'beside a base file as its variants, each with its resolution, and '
        'not as assets of their own', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring(['assets/', 'assets/2.0x/']),
        'assets/logo.png': '1',
        'assets/2.0x/logo.png': '22',
        'assets/3x/logo.png': '333',
        'assets/1.5x/logo.png': '4444',
        'assets/flat.png': '1',
      });

      expect(_described(inventory), [
        'assets/flat.png 1',
        'assets/logo.png 1 (1.5x 4, 2.0x 2, 3.0x 3)',
      ]);
    });

    test('finds the variants of a file entry, and records a variant whose '
        'base file does not exist, from a file entry and in a declared '
        'directory, as a variant without its base', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring(['assets/only_variants.png', 'images/']),
        'assets/2.0x/only_variants.png': '22',
        'images/kept.png': '1',
        'images/3.0x/kept.png': '333',
        'images/3.0x/orphan.png': '333',
      });

      expect(_described(inventory), [
        'assets/only_variants.png none (2.0x 2)',
        'images/kept.png 1 (3.0x 3)',
        'images/orphan.png none (3.0x 3)',
      ]);
      final orphan = inventory.assets.last;
      expect(orphan.hasBase, isFalse);
      expect(orphan.place, 'images/3.0x/orphan.png');
    });

    test('takes a directory named like the resolution directories of '
        "Flutter's tool for one, whatever stands before the number", () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/logo.png': '1',
        'assets/icons_2x/logo.png': '22',
      });

      expect(_described(inventory), ['assets/logo.png 1 (2.0x 2)']);
    });

    test('holds nothing for an entry that names nothing on disk, nor for '
        "another package's asset", () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring([
          'assets/missing.png',
          'assets/missing/',
          'packages/other/assets/logo.png',
        ]),
      });

      expect(inventory.assets, isEmpty);
    });

    test('holds nothing for an absolute entry, which the tool of Flutter '
        'refuses, nor for one that leads out of the package', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': _declaring([
          '/etc/hosts',
          '../outside/',
          'assets/../../outside/out.png',
          'assets/../assets/logo.png',
        ]),
        'assets/logo.png': '1',
      });

      expect(_described(inventory), ['assets/logo.png 1']);
    });

    test('holds a file that is a link, as the tool of Flutter bundles the '
        'file it leads to, a base file and a variant alike', () async {
      final root = await temporaryProject({
        'pubspec.yaml': _declaring(['assets/']),
        'elsewhere/out.png': '12345',
        'elsewhere/out@2.png': '1234567',
      });
      Directory(p.join(root, 'assets', '2.0x')).createSync(recursive: true);
      Link(
        p.join(root, 'assets', 'linked.png'),
      ).createSync(p.join('..', 'elsewhere', 'out.png'));
      Link(
        p.join(root, 'assets', '2.0x', 'linked.png'),
      ).createSync(p.join(root, 'elsewhere', 'out@2.png'));
      final project = Project(root);
      addTearDown(project.dispose);

      expect(_described(AssetInventory.read(project)), [
        'assets/linked.png 5 (2.0x 7)',
      ]);
    }, testOn: '!windows');

    test('holds no font that flutter: fonts: declares', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': '''
name: app
flutter:
  assets:
    - assets/logo.png
  fonts:
    - family: Brand
      fonts:
        - asset: fonts/Brand-Regular.ttf
''',
        'assets/logo.png': '1',
        'fonts/Brand-Regular.ttf': '1',
      });

      expect(_described(inventory), ['assets/logo.png 1']);
    });

    test('is empty, with no error, for a package with no pubspec, no '
        'flutter: section, no assets: list or a pubspec that is no '
        'YAML', () async {
      for (final pubspec in [
        null,
        'name: app\n',
        'name: app\nflutter:\n  uses-material-design: true\n',
        'name: app\nflutter: [\n',
      ]) {
        final inventory = await _inventoryOf({
          'pubspec.yaml': ?pubspec,
          'assets/logo.png': '1',
        });

        expect(inventory.assets, isEmpty, reason: pubspec);
      }
    });

    test('has the name of the package, whether it can be published, and '
        'every text of the pubspec outside flutter: assets:', () async {
      final inventory = await _inventoryOf({
        'pubspec.yaml': '''
name: app
publish_to: none
flutter:
  assets:
    - assets/logo.png
icons_tool:
  image_path: assets/icon/icon.png
''',
        'assets/logo.png': '1',
      });

      expect(inventory.packageName, 'app');
      expect(inventory.isPublishable, isFalse);
      expect(inventory.namedInPubspec, contains('assets/icon/icon.png'));
      expect(inventory.namedInPubspec, isNot(contains('assets/logo.png')));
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

/// The asset inventory of a project made of [files].
Future<AssetInventory> _inventoryOf(Map<String, String> files) async {
  final project = Project(await temporaryProject(files));
  addTearDown(project.dispose);
  return AssetInventory.read(project);
}

/// Each asset of [inventory] as its base path and the size of its base
/// file, `none` where there is no base file, and its variants in brackets.
List<String> _described(AssetInventory inventory) => [
  for (final asset in inventory.assets)
    [
      asset.path,
      '${asset.size ?? 'none'}',
      if (asset.variants.isNotEmpty)
        '(${[for (final variant in asset.variants) '${variant.resolution.toStringAsFixed(1)}x ${variant.size}'].join(', ')})',
    ].join(' '),
];
