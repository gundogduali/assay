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

    test('have their code and their severity in lower case, and keep a '
        'severity that is no text as it is written, since the analyzer '
        'reads `false` as `ignore`', () {
      final configuration = _read('''
analyzer:
  errors:
    Unused_Import: IGNORE
    dead_code: false
''');

      expect(_severitiesOf(configuration), [
        'unused_import: ignore ($_root)',
        'dead_code: false ($_root)',
      ]);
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
