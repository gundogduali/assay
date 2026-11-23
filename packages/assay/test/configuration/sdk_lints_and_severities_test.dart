import 'package:assay/assay.dart';
import 'package:test/test.dart';

final Uri _root = Uri.parse('file:///project/analysis_options.yaml');

const _core = 'package:assay_lints/core.yaml';

const _corePreset = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: true
''';

/// The configuration of a project whose root options file holds [text],
/// and whose other options files are [files], each by its address.
Configuration _read(String text, {Map<String, String> files = const {}}) =>
    readConfiguration(
      optionsFile: _root,
      text: text,
      readIncluded: (address) => files['$address'],
      rules: ruleRegistry,
    );

/// The SDK lints of [configuration], each as `<lint>: <on> (<file>)`.
List<String> _sdkLintsOf(Configuration configuration) => [
  for (final MapEntry(key: lint, value: isOn) in configuration.sdkLints.entries)
    '$lint: ${isOn.value} (${isOn.file})',
];

/// The severities of [configuration], each as
/// `<code>: <severity> (<file>)`.
List<String> _severitiesOf(Configuration configuration) => [
  for (final MapEntry(key: code, value: severity)
      in configuration.analyzerErrors.entries)
    '$code: ${severity.value} (${severity.file})',
];

void main() {
  group('the SDK lints of a configuration', () {
    test('are those a list under `linter.rules` names, each switched on', () {
      final configuration = _read('''
linter:
  rules:
    - avoid_print
    - unawaited_futures
''');

      expect(_sdkLintsOf(configuration), [
        'avoid_print: true ($_root)',
        'unawaited_futures: true ($_root)',
      ]);
    });

    test('are those a map under `linter.rules` names, each switched on or '
        'off as the analyzer reads it: on with `true` or a severity, off '
        'with `false`', () {
      final configuration = _read('''
linter:
  rules:
    avoid_print: true
    unawaited_futures: false
    prefer_final_locals: warning
''');

      expect(_sdkLintsOf(configuration), [
        'avoid_print: true ($_root)',
        'unawaited_futures: false ($_root)',
        'prefer_final_locals: true ($_root)',
      ]);
    });

    test('are none where no file has a `linter` section, and none of a '
        'section without rules', () {
      expect(_read('').sdkLints, isEmpty);
      expect(_read('linter:\n').sdkLints, isEmpty);
      expect(_read('linter:\n  rules:\n').sdkLints, isEmpty);
    });

    test('are applied name by name, a file over the files it includes, '
        'whichever form each of them has, and say which file decides', () {
      final configuration = _read(
        '''
include: shared.yaml
linter:
  rules:
    unawaited_futures: false
    prefer_final_locals: true
''',
        files: {
          'file:///project/shared.yaml': '''
linter:
  rules:
    - avoid_print
    - unawaited_futures
''',
        },
      );

      expect(_sdkLintsOf(configuration), [
        'avoid_print: true (file:///project/shared.yaml)',
        'unawaited_futures: false ($_root)',
        'prefer_final_locals: true ($_root)',
      ]);
    });

    test('are applied in the order the files are included in', () {
      final configuration = _read(
        'include: [first.yaml, second.yaml]\n',
        files: {
          'file:///project/first.yaml':
              'linter:\n  rules:\n    avoid_print: true\n',
          'file:///project/second.yaml':
              'linter:\n  rules:\n    avoid_print: false\n',
        },
      );

      expect(_sdkLintsOf(configuration), [
        'avoid_print: false (file:///project/second.yaml)',
      ]);
    });

    test('are dropped by a `linter` section that is no map, as the '
        'analyzer drops them', () {
      final configuration = _read(
        'include: shared.yaml\nlinter: none\n',
        files: {
          'file:///project/shared.yaml':
              'linter:\n  rules:\n    - avoid_print\n',
        },
      );

      expect(configuration.sdkLints, isEmpty);
    });

    test('are dropped by a `linter.rules` that is a word or a number, as '
        'the analyzer drops them: one line takes away what a preset '
        'switched on', () {
      for (final written in ['none', '5']) {
        final configuration = _read(
          'include: $_core\nlinter:\n  rules: $written\n',
          files: {
            _core: '$_corePreset\nlinter:\n  rules:\n    avoid_print: true\n',
          },
        );

        expect(configuration.sdkLints, isEmpty, reason: written);
      }
    });

    test('have a lint off whose value is neither `true`, `false` nor a '
        'severity, as the analyzer takes no such entry, and say that the '
        'file which wrote it decides', () {
      final shared = {
        'file:///project/shared.yaml':
            'linter:\n  rules:\n    avoid_print: true\n',
      };
      for (final written in ['5', '1.5', '[warning]']) {
        final configuration = _read(
          'include: shared.yaml\nlinter:\n  rules:\n    avoid_print: $written\n',
          files: shared,
        );

        expect(
          configuration.sdkLints['avoid_print']?.value ?? false,
          isFalse,
          reason: written,
        );
      }
      expect(
        _sdkLintsOf(
          _read(
            'include: shared.yaml\nlinter:\n  rules:\n    avoid_print: 5\n',
            files: shared,
          ),
        ),
        ['avoid_print: false ($_root)'],
      );
    });

    test('keep the lint of an included file where a file names it and '
        'writes no value', () {
      final configuration = _read(
        'include: shared.yaml\nlinter:\n  rules:\n    avoid_print:\n',
        files: {
          'file:///project/shared.yaml':
              'linter:\n  rules:\n    avoid_print: true\n',
        },
      );

      expect(_sdkLintsOf(configuration), [
        'avoid_print: true (file:///project/shared.yaml)',
      ]);
    });

    test('are replaced whole where a list of names meets a map that holds '
        'more than `true` and `false`: the analyzer merges the two forms '
        'only with a map of switches', () {
      final listOverSeverities = _read(
        'include: shared.yaml\nlinter:\n  rules:\n    - unawaited_futures\n',
        files: {
          'file:///project/shared.yaml':
              'linter:\n  rules:\n    avoid_print: warning\n',
        },
      );
      final noValueOverList = _read(
        'include: shared.yaml\nlinter:\n  rules:\n    avoid_print:\n',
        files: {
          'file:///project/shared.yaml':
              'linter:\n  rules:\n    - avoid_print\n    - unawaited_futures\n',
        },
      );

      expect(_sdkLintsOf(listOverSeverities), [
        'unawaited_futures: true ($_root)',
      ]);
      expect(_sdkLintsOf(noValueOverList), ['avoid_print: false ($_root)']);
    });

    test('take, of two entries whose names differ in case only, the one '
        'written last, as the analyzer does', () {
      final configuration = _read(
        'include: shared.yaml\nlinter:\n  rules:\n    Avoid_Print: false\n',
        files: {
          'file:///project/shared.yaml':
              'linter:\n  rules:\n    avoid_print: true\n',
        },
      );

      expect(_sdkLintsOf(configuration), ['avoid_print: false ($_root)']);
    });

    test('are merged file by file as the analyzer merges them: what a file '
        'drops is dropped of the files it includes, and not of a file '
        'that is included beside it', () {
      final configuration = _read(
        'include: [first.yaml, second.yaml]\n',
        files: {
          'file:///project/first.yaml':
              'linter:\n  rules:\n    avoid_print: true\n',
          'file:///project/second.yaml':
              'include: odd.yaml\n'
              'linter:\n  rules:\n    unawaited_futures: true\n',
          'file:///project/odd.yaml': 'linter: 5\n',
        },
      );

      expect(_sdkLintsOf(configuration), [
        'avoid_print: true (file:///project/first.yaml)',
        'unawaited_futures: true (file:///project/second.yaml)',
      ]);
    });

    test('are named in lower case', () {
      expect(_sdkLintsOf(_read('linter:\n  rules:\n    - Avoid_Print\n')), [
        'avoid_print: true ($_root)',
      ]);
    });

    test('are those of a preset as well, and add no configuration error', () {
      final configuration = _read(
        'include: $_core\n',
        files: {
          _core: '$_corePreset\nlinter:\n  rules:\n    avoid_print: true\n',
        },
      );

      expect(configuration.errors, isEmpty);
      expect(_sdkLintsOf(configuration), ['avoid_print: true ($_core)']);
    });
  });

  group('the severities of a configuration', () {
    test('are those under `analyzer.errors`, each as written', () {
      final configuration = _read('''
analyzer:
  errors:
    unused_import: ignore
    dead_code: info
    todo: warning
    invalid_assignment: error
''');

      expect(_severitiesOf(configuration), [
        'unused_import: ignore ($_root)',
        'dead_code: info ($_root)',
        'todo: warning ($_root)',
        'invalid_assignment: error ($_root)',
      ]);
    });

    test('are none where no file has such a section', () {
      expect(_read('').analyzerErrors, isEmpty);
      expect(
        _read('analyzer:\n  exclude: [lib/a/**]\n').analyzerErrors,
        isEmpty,
      );
      expect(_read('analyzer:\n  errors:\n').analyzerErrors, isEmpty);
    });

    test('are applied code by code, a file over the files it includes, and '
        'say which file gives each', () {
      final configuration = _read(
        '''
include: shared.yaml
analyzer:
  errors:
    unused_import: ignore
''',
        files: {
          'file:///project/shared.yaml': '''
analyzer:
  errors:
    unused_import: error
    dead_code: warning
''',
        },
      );

      expect(_severitiesOf(configuration), [
        'unused_import: ignore ($_root)',
        'dead_code: warning (file:///project/shared.yaml)',
      ]);
    });

    test('have their code and their severity in lower case, and are '
        '`ignore` where `false` is written, which the analyzer reads as '
        'that', () {
      final configuration = _read('''
analyzer:
  errors:
    Unused_Import: IGNORE
    dead_code: false
''');

      expect(_severitiesOf(configuration), [
        'unused_import: ignore ($_root)',
        'dead_code: ignore ($_root)',
      ]);
    });

    test('are dropped by an `analyzer.errors` or an `analyzer` that is '
        'written and is no map, as the analyzer drops them: one line '
        'takes away what a preset raised', () {
      for (final own in [
        'analyzer:\n  errors: none\n',
        'analyzer:\n  errors: 5\n',
        'analyzer:\n  errors: []\n',
        'analyzer: 5\n',
        'analyzer: []\n',
      ]) {
        final configuration = _read(
          'include: $_core\n$own',
          files: {
            _core:
                '$_corePreset\nanalyzer:\n  errors:\n'
                '    empty_catches: warning\n',
          },
        );

        expect(configuration.analyzerErrors, isEmpty, reason: own);
      }
    });

    test('stay as the included file gives them under an `analyzer.errors` '
        'or an `analyzer` with nothing written, and under an empty map', () {
      for (final own in [
        'analyzer:\n  errors:\n',
        'analyzer:\n  errors: {}\n',
        'analyzer:\n',
        'analyzer:\n  errors:\n    empty_catches:\n',
      ]) {
        final configuration = _read(
          'include: shared.yaml\n$own',
          files: {
            'file:///project/shared.yaml':
                'analyzer:\n  errors:\n    empty_catches: warning\n',
          },
        );

        expect(_severitiesOf(configuration), [
          'empty_catches: warning (file:///project/shared.yaml)',
        ], reason: own);
      }
    });

    test('give a code no severity where the value written last for it is '
        'none the analyzer knows, which takes the included one away', () {
      for (final written in ['nope', '5', 'true', '[ignore]']) {
        final configuration = _read(
          'include: shared.yaml\n'
          'analyzer:\n  errors:\n    empty_catches: $written\n',
          files: {
            'file:///project/shared.yaml':
                'analyzer:\n  errors:\n    empty_catches: warning\n',
          },
        );

        expect(configuration.analyzerErrors, isEmpty, reason: written);
      }
    });

    test('take, of two entries whose codes differ in case only, the one '
        'written first, as the analyzer does: a code in upper case does '
        'not override the included one in lower case', () {
      final overIncluded = _read(
        'include: shared.yaml\n'
        'analyzer:\n  errors:\n    EMPTY_CATCHES: ignore\n',
        files: {
          'file:///project/shared.yaml':
              'analyzer:\n  errors:\n    empty_catches: warning\n',
        },
      );
      final alone = _read('analyzer:\n  errors:\n    EMPTY_CATCHES: ignore\n');

      expect(_severitiesOf(overIncluded), [
        'empty_catches: warning (file:///project/shared.yaml)',
      ]);
      expect(_severitiesOf(alone), ['empty_catches: ignore ($_root)']);
    });

    test('leave out what is no single value', () {
      final configuration = _read('''
analyzer:
  errors:
    unused_import: [ignore]
    dead_code:
''');

      expect(configuration.analyzerErrors, isEmpty);
    });
  });

  group('the strict language modes of a configuration', () {
    const strict =
        'analyzer:\n  language:\n'
        '    strict-casts: true\n'
        '    strict-inference: true\n'
        '    strict-raw-types: true\n';
    const shared = {'file:///project/shared.yaml': strict};
    List<String> modesOf(Configuration configuration) => [
      for (final MapEntry(key: mode, value: isOn)
          in configuration.languageModes.entries)
        '$mode: ${isOn.value} (${isOn.file})',
    ];

    test('are those under `analyzer.language`, each with whether it is on '
        'and the file that says so, and none where no file names one', () {
      expect(modesOf(_read(strict)), [
        'strict-casts: true ($_root)',
        'strict-inference: true ($_root)',
        'strict-raw-types: true ($_root)',
      ]);
      expect(_read('').languageModes, isEmpty);
      expect(_read('analyzer:\n  language:\n').languageModes, isEmpty);
    });

    test('are applied mode by mode, a file over the files it includes', () {
      final configuration = _read(
        'include: shared.yaml\n'
        'analyzer:\n  language:\n    strict-casts: false\n',
        files: shared,
      );

      expect(modesOf(configuration), [
        'strict-casts: false ($_root)',
        'strict-inference: true (file:///project/shared.yaml)',
        'strict-raw-types: true (file:///project/shared.yaml)',
      ]);
    });

    test('have a mode off whose value is not `true` or `false`, as the '
        'analyzer has it, and keep the included one where nothing is '
        'written', () {
      for (final written in ['5', "'true'", 'nope']) {
        final configuration = _read(
          'include: shared.yaml\n'
          'analyzer:\n  language:\n    strict-casts: $written\n',
          files: shared,
        );

        expect(
          configuration.languageModes['strict-casts']?.value,
          isFalse,
          reason: written,
        );
      }
      expect(
        _read(
          'include: shared.yaml\nanalyzer:\n  language:\n    strict-casts:\n',
          files: shared,
        ).languageModes['strict-casts']?.value,
        isTrue,
      );
    });

    test('are dropped by an `analyzer.language` or an `analyzer` that is '
        'written and is no map, as the analyzer drops them, and are not '
        'named by a key that differs in case or by any other key', () {
      for (final own in ['analyzer:\n  language: 5\n', 'analyzer: 5\n']) {
        expect(
          _read('include: shared.yaml\n$own', files: shared).languageModes,
          isEmpty,
          reason: own,
        );
      }
      expect(
        modesOf(
          _read(
            'analyzer:\n  language:\n'
            '    Strict-Casts: true\n    strict-everything: true\n',
          ),
        ),
        isEmpty,
      );
    });
  });

  group('the path globs of `analyzer.exclude`', () {
    const shared = {
      'file:///project/shared.yaml': 'analyzer:\n  exclude: ["build/**"]\n',
    };
    List<String> excludedBy(String own) => [
      for (final declared in _read(
        'include: shared.yaml\n$own',
        files: shared,
      ).analyzerExclude)
        '${declared.pattern} (${declared.file})',
    ];

    test('are those of every file, each with the file it is written in', () {
      expect(excludedBy('analyzer:\n  exclude: ["gen/**", "build/**"]\n'), [
        'build/** (file:///project/shared.yaml)',
        'gen/** ($_root)',
        'build/** ($_root)',
      ]);
    });

    test('are dropped by an `analyzer.exclude` or an `analyzer` that is '
        'written and is no list or map, as the analyzer drops them', () {
      expect(excludedBy('analyzer:\n  exclude: none\n'), isEmpty);
      expect(excludedBy('analyzer: 5\n'), isEmpty);
      expect(excludedBy('analyzer:\n  exclude:\n'), [
        'build/** (file:///project/shared.yaml)',
      ]);
    });
  });

  group('the files of the adopted preset', () {
    test('are none where no preset is adopted', () {
      expect(_read('').presetFiles, isEmpty);
      expect(
        _read(
          'include: shared.yaml\n',
          files: {'file:///project/shared.yaml': ''},
        ).presetFiles,
        isEmpty,
      );
    });

    test('are the file of the preset, and not a file beside it', () {
      final configuration = _read(
        'include: [shared.yaml, $_core]\n',
        files: {_core: _corePreset, 'file:///project/shared.yaml': ''},
      );

      expect(configuration.presetFiles, {Uri.parse(_core)});
    });

    test('are every file the preset includes as well, directly or through '
        'another', () {
      final configuration = _read(
        'include: $_core\n',
        files: {
          _core: 'include: sdk_lints.yaml\n$_corePreset',
          'package:assay_lints/sdk_lints.yaml':
              'include: package:other/all.yaml\n',
          'package:other/all.yaml': 'linter:\n  rules:\n    - avoid_print\n',
        },
      );

      expect(configuration.errors, isEmpty);
      expect(configuration.presetFiles, {
        Uri.parse(_core),
        Uri.parse('package:assay_lints/sdk_lints.yaml'),
        Uri.parse('package:other/all.yaml'),
      });
      expect(_sdkLintsOf(configuration), [
        'avoid_print: true (package:other/all.yaml)',
      ]);
    });
  });
}
