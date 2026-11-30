import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/package_checks.dart';

/// The version of the packages of [_pubspecs].
const _version = '1.2.0';

/// The pubspecs of three packages that are right, at [_version].
Map<String, Map<Object?, Object?>> _pubspecs() => {
  'assay': {'name': 'assay', 'version': _version},
  'assay_cli': {
    'name': 'assay_cli',
    'version': _version,
    'dependencies': {'assay': _version, 'args': '^2.6.0'},
    'executables': {'assay': null},
  },
  'assay_lints': {'name': 'assay_lints', 'version': _version},
};

/// A preset that names the plugin at [version].
Map<String, Object?> _preset(String version) => {
  'plugins': {
    'assay': {
      'version': version,
      'diagnostics': {'avoid_late': true},
    },
  },
};

const _lintsFiles = [
  'CHANGELOG.md',
  'LICENSE',
  'README.md',
  'example/README.md',
  'lib/core.yaml',
  'lib/recommended.yaml',
  'lib/strict.yaml',
  'pubspec.yaml',
];

void main() {
  group('the check of one version number', () {
    test('passes three packages at one version, the program depending on '
        'exactly that version of assay and installing the command', () {
      expect(oneVersionProblems(_pubspecs()), isEmpty);
    });

    test('fails when one package is raised and the others are not', () {
      final pubspecs = _pubspecs()
        ..['assay_lints'] = {'name': 'assay_lints', 'version': '1.3.0'};

      expect(oneVersionProblems(pubspecs), [
        'assay_lints is at 1.3.0, and assay at 1.2.0.',
      ]);
    });

    test('fails when the program depends on assay by a range, or at '
        'another version', () {
      for (final constraint in ['^1.2.0', '1.1.0']) {
        final pubspecs = _pubspecs();
        pubspecs['assay_cli'] = {
          ...?pubspecs['assay_cli'],
          'dependencies': {'assay': constraint},
        };

        expect(oneVersionProblems(pubspecs), [
          'assay_cli depends on assay at `$constraint`, and not at exactly '
              '1.2.0.',
        ], reason: constraint);
      }
    });

    test('fails when the program installs no command `assay`, or another '
        'one under its name', () {
      for (final executables in [
        null,
        {'assay_cli': null},
        {'assay': 'main'},
      ]) {
        final pubspecs = _pubspecs();
        pubspecs['assay_cli'] = {
          ...?pubspecs['assay_cli'],
          'executables': executables,
        };

        expect(
          oneVersionProblems(pubspecs),
          hasLength(1),
          reason: '$executables',
        );
      }
    });
  });

  group('the check of the version pins', () {
    test('passes presets that name the plugin at the version of '
        'assay_lints', () {
      expect(
        versionPinProblems(
          version: '1.2.0',
          presets: {for (final name in presetNames) name: _preset('1.2.0')},
        ),
        isEmpty,
      );
    });

    test('fails when the version is raised and a preset is not', () {
      expect(
        versionPinProblems(
          version: '1.3.0',
          presets: {
            'core': _preset('1.3.0'),
            'recommended': _preset('1.2.0'),
            'strict': _preset('1.3.0'),
          },
        ),
        [
          'The preset recommended pins the plugin to `1.2.0`, and '
              'assay_lints is at 1.3.0.',
        ],
      );
    });

    test('fails on a preset that names the plugin by a range, by path, or '
        'not at all', () {
      expect(
        versionPinProblems(
          version: '1.2.0',
          presets: {
            'core': _preset('^1.2.0'),
            'recommended': {
              'plugins': {
                'assay': {'path': '../assay'},
              },
            },
          },
        ),
        [
          'The preset core pins the plugin to `^1.2.0`, and assay_lints is '
              'at 1.2.0.',
          'The preset recommended loads the plugin by path.',
          'The preset strict has no plugins.assay entry.',
        ],
      );
    });
  });

  group('the check of the package of the presets', () {
    const pubspec = {
      'name': 'assay_lints',
      'environment': {'sdk': '^3.11.0'},
    };

    test('passes a package of no dependency on Dart 3.11 and later that '
        'publishes the three presets and the files every package '
        'carries', () {
      expect(
        lintsPackageProblems(pubspec: pubspec, files: _lintsFiles),
        isEmpty,
      );
    });

    test('fails on a dependency of any kind, a development dependency '
        'included', () {
      for (final section in dependencySections) {
        expect(
          lintsPackageProblems(
            pubspec: {
              ...pubspec,
              section: {'meta': '^1.16.0'},
            },
            files: _lintsFiles,
          ),
          ['assay_lints has the section `$section`.'],
        );
      }
    });

    test('fails on another SDK constraint', () {
      expect(
        lintsPackageProblems(
          pubspec: {
            ...pubspec,
            'environment': {'sdk': '^3.0.0'},
          },
          files: _lintsFiles,
        ),
        ['assay_lints asks for the SDK `^3.0.0`, and not `^3.11.0`.'],
      );
    });

    test('fails on a file more, Dart code among it, and on a preset '
        'missing', () {
      expect(
        lintsPackageProblems(
          pubspec: pubspec,
          files: [
            ..._lintsFiles.where((file) => file != 'lib/strict.yaml'),
            'lib/assay_lints.dart',
          ],
        ),
        [
          'assay_lints would publish `lib/assay_lints.dart`.',
          'assay_lints would not publish `lib/strict.yaml`.',
        ],
      );
    });
  });

  group('the check that nothing unpublished leaks', () {
    test('passes the code of a package with the files every package '
        'carries', () {
      expect(
        leakProblems('assay_cli', [
          'CHANGELOG.md',
          'LICENSE',
          'README.md',
          'bin/assay.dart',
          'example/README.md',
          'lib/assay_cli.dart',
          'pubspec.yaml',
        ]),
        isEmpty,
      );
      expect(leakProblems('assay_lints', _lintsFiles), isEmpty);
    });

    test('fails on a test, a fixture, the corpus and its harness, and any '
        'other file outside the code of the package, naming what it '
        'is', () {
      expect(
        leakProblems('assay', [
          'lib/assay.dart',
          'test/presets_test.dart',
          'test/fixtures/project/pubspec.yaml',
          'corpus/README.md',
          'tool/corpus_harness/bin/corpus.dart',
          'analysis_options.yaml',
          'bin/assay.dart',
        ]),
        [
          'assay would publish `test/presets_test.dart`, a test.',
          'assay would publish `test/fixtures/project/pubspec.yaml`, a '
              'fixture.',
          'assay would publish `corpus/README.md`, of the corpus.',
          'assay would publish `tool/corpus_harness/bin/corpus.dart`, of '
              'the corpus harness.',
          'assay would publish `analysis_options.yaml`.',
          'assay would publish `bin/assay.dart`.',
        ],
      );
    });

    test('fails on a test, a fixture and a development variant also below '
        'the code of the package', () {
      expect(
        leakProblems('assay_cli', [
          'lib/src/rule_test.dart',
          'lib/fixtures/p/pubspec.yaml',
          'lib/development_variants/core.yml',
          'lib/src/test_side.dart',
        ]),
        [
          'assay_cli would publish `lib/src/rule_test.dart`, a test.',
          'assay_cli would publish `lib/fixtures/p/pubspec.yaml`, a fixture.',
          'assay_cli would publish `lib/development_variants/core.yml`, a '
              'development variant.',
        ],
      );
    });
  });

  group('the check of the development variants', () {
    test('fails on a development variant listed for publication, by its '
        'directory or by a plugin it loads by path', () {
      const byPath = {
        'plugins': {
          'assay': {'path': '../../packages/assay'},
        },
      };
      final options = {
        'lib/strict.yaml': byPath,
        'lib/core.yaml': _preset('1.2.0'),
      };

      expect(
        variantProblems('assay_lints', [
          'lib/core.yaml',
          'lib/strict.yaml',
          'development_variants/core.yaml',
          'README.md',
        ], (file) => options[file]),
        [
          'assay_lints would publish the development variant '
              '`lib/strict.yaml`.',
          'assay_lints would publish the development variant '
              '`development_variants/core.yaml`.',
        ],
      );
    });
  });

  test('options files are read whether they end in .yaml or in .yml', () {
    expect(isYamlFile('lib/core.yml'), isTrue);
    expect(isYamlFile('lib/core.yaml'), isTrue);
    expect(isYamlFile('lib/core.dart'), isFalse);
  });

  group('the check of the files every package carries', () {
    const files = [
      'CHANGELOG.md',
      'LICENSE',
      'README.md',
      'example/README.md',
      'pubspec.yaml',
    ];

    test('passes a changelog whose first entry is the version, and a '
        'readme that activates the program at it', () {
      expect(
        carriedFilesProblems(
          'assay_cli',
          version: '1.2.0',
          files: files,
          texts: (
            readme: 'dart pub global activate assay_cli 1.2.0\n',
            changelog: '## 1.2.0\n\n- Changed.\n\n## 1.1.0\n',
          ),
        ),
        isEmpty,
      );
    });

    test(
      'fails on a licence, example, readme or changelog that is not published, a '
      'changelog of another version and a readme that activates another '
      'version',
      () {
        expect(
          carriedFilesProblems(
            'assay_cli',
            version: '1.3.0',
            files: const ['pubspec.yaml', 'README.md', 'CHANGELOG.md'],
            texts: (
              readme: 'dart pub global activate assay_cli 1.2.0\n',
              changelog: '## 1.2.0\n',
            ),
          ),
          [
            'assay_cli would not publish `LICENSE`.',
            'assay_cli would not publish `example/README.md`.',
            'The first entry of the changelog of assay_cli is `1.2.0`, and the '
                'package is at 1.3.0.',
            'The readme of assay_cli activates assay_cli 1.2.0, and the '
                'package is at 1.3.0.',
          ],
        );
      },
    );
  });
}
