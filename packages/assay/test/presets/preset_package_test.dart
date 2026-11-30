import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/preset_package_check.dart';
import '../support/workspace.dart';

void main() {
  group('the check of the package of the presets', () {
    const pubspec = {
      'name': 'assay_lints',
      'environment': {'sdk': '^3.11.0'},
    };
    const files = [
      'pubspec.yaml',
      'LICENSE',
      'lib/core.yaml',
      'lib/recommended.yaml',
      'lib/strict.yaml',
    ];

    test('passes a package of the three preset files and the files every '
        'package carries, with a readme, a changelog and an example or '
        'without', () {
      expect(presetPackageProblems(pubspec: pubspec, files: files), isEmpty);
      expect(
        presetPackageProblems(
          pubspec: pubspec,
          files: [...files, 'README.md', 'CHANGELOG.md', 'example/README.md'],
        ),
        isEmpty,
      );
    });

    test('fails on a dependency of any kind, a development dependency '
        'included, also on an empty section', () {
      for (final section in const [
        'dependencies',
        'dev_dependencies',
        'dependency_overrides',
      ]) {
        expect(
          presetPackageProblems(
            pubspec: {
              ...pubspec,
              section: {'test': '^1.0.0'},
            },
            files: files,
          ),
          ['The pubspec has the section `$section`.'],
        );
        expect(
          presetPackageProblems(
            pubspec: {...pubspec, section: null},
            files: files,
          ),
          hasLength(1),
          reason: section,
        );
      }
    });

    test('fails on Dart code, wherever it is', () {
      expect(
        presetPackageProblems(
          pubspec: pubspec,
          files: [...files, 'lib/assay_lints.dart', 'test/presets_test.dart'],
        ),
        [
          'The file `lib/assay_lints.dart` is Dart code.',
          'The file `test/presets_test.dart` is Dart code.',
        ],
      );
    });

    test('fails on a file that is neither a preset file nor a file every '
        'package carries: a fourth options file, an options file of the '
        'package itself', () {
      expect(
        presetPackageProblems(
          pubspec: pubspec,
          files: [...files, 'lib/extra.yaml', 'analysis_options.yaml'],
        ),
        [
          'The file `lib/extra.yaml` is neither a preset file nor a file '
              'every package carries.',
          'The file `analysis_options.yaml` is neither a preset file nor a '
              'file every package carries.',
        ],
      );
    });

    test('fails on a missing preset file', () {
      expect(
        presetPackageProblems(
          pubspec: pubspec,
          files: files.where((file) => file != 'lib/strict.yaml'),
        ),
        ['The preset file `lib/strict.yaml` is missing.'],
      );
    });
  });

  group('the assay_lints package', () {
    final packages = workspacePackages();
    final root = packages['assay_lints'] ?? '';
    final pubspec = readPubspec(root);

    test('is the three preset files and the files every package carries, '
        'with no Dart code and no dependency of any kind, so that a project '
        'that adopts a preset takes nothing into its dependency '
        'resolution', () {
      expect(
        presetPackageProblems(pubspec: pubspec, files: _publishedFilesOf(root)),
        isEmpty,
      );
      expect(resolvedDependencyGraph()['assay_lints'], isEmpty);
    });

    test('asks for no more than the SDK the other packages ask for, Dart '
        '3.11 and later', () {
      expect(pubspec['environment'], {'sdk': '^3.11.0'});
      expect(
        pubspec['environment'],
        readPubspec(packages['assay'] ?? '')['environment'],
      );
    });

    test('is the only package that holds a preset file: the packages of the '
        'rules and of the command-line program carry no copy of one', () {
      for (final package in const ['assay', 'assay_cli']) {
        final lib = Directory(p.join(packages[package] ?? '', 'lib'));
        expect(lib.existsSync(), isTrue, reason: package);
        expect(
          [
            for (final file in lib.listSync(recursive: true))
              if (file is File && p.extension(file.path) == '.yaml')
                p.relative(file.path, from: lib.path),
          ],
          isEmpty,
          reason: package,
        );
      }
    });
  });
}

/// The files the package at [root] would publish, each by its path in the
/// package with forward slashes: every file below it but those of the
/// `.dart_tool` directory, which holds what the tools write and which no
/// package publishes.
List<String> _publishedFilesOf(String root) => [
  for (final file in Directory(root).listSync(recursive: true))
    if (file is File)
      if (p.split(p.relative(file.path, from: root)).first != '.dart_tool')
        p.posix.joinAll(p.split(p.relative(file.path, from: root))),
];
