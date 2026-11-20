import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/temporary_project.dart';

void main() {
  group('config, on a fixture project that adopts the core preset through a '
      'chain of options files,', () {
    late _Run run;

    setUpAll(() async {
      run = await _config(fixtureProject('tuned_project'));
    });

    test('exits with 0', () {
      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
    });

    test('prints the preset, the rules on and off, every rule parameter '
        'with the file its value came from, and the configuration '
        'errors', () {
      expect(run.out, '''
options file: analysis_options.yaml
preset: core, the development variant
rule map: ${developmentVariantAddress('core')}

excluded paths:
  assay.exclude: ["**/*.g.dart","**/*.freezed.dart","**/*.gen.dart","**/*.mocks.dart","**/app_localizations.dart","**/app_localizations_*.dart"]  (default)
  analyzer.exclude: []

rules on:
  avoid_dynamic  blocking
    exclude: ["lib/interop/**"]  (analysis_options.yaml)
    allow_json_maps: false  (options/shared.yaml)
  avoid_non_null_assertion  blocking
    exclude: []  (default)
  avoid_swallowed_errors  blocking
    exclude: []  (default)
  no_placeholder_implementation  blocking
    exclude: []  (default)
    markers: ["TODO","FIXME"]  (default)
  suppression_requires_justification  blocking
    exclude: []  (default)

rules switched off: none

rules the rule map does not switch on: none

configuration errors: none
''');
    });
  });

  group('config', () {
    test('names a rule that the project switched off, with the file that '
        'switches it off, and no longer lists it as on', () async {
      final run = await _config(fixtureProject('switched_off_project'));

      expect(run.exitCode, 0);
      expect(
        run.out,
        contains(
          '\nrules switched off:\n'
          '  avoid_dynamic  blocking  (analysis_options.yaml)\n',
        ),
      );
      expect(
        run.out,
        contains(
          '\nrules on:\n'
          '  avoid_non_null_assertion  blocking\n',
        ),
      );
    });

    test('names the excluded paths with the file each list came '
        'from', () async {
      final run = await _config(fixtureProject('violating_project'));

      expect(
        run.out,
        contains(
          '\nexcluded paths:\n'
          '  assay.exclude: ["lib/legacy/**"]  (analysis_options.yaml)\n'
          '  analyzer.exclude: ["lib/vendored/**"]  (analysis_options.yaml)\n',
        ),
      );
    });

    test('names the preset a project adopts as package:assay/core.yaml, '
        'and does not call it a development variant', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay/core.yaml\n',
      });

      final run = await _config(project);

      expect(run.exitCode, 0);
      expect(
        run.out,
        startsWith(
          'options file: analysis_options.yaml\n'
          'preset: core\n'
          'rule map: package:assay/core.yaml\n',
        ),
      );
      expect(run.out, contains('\nrules on:\n  avoid_dynamic  blocking\n'));
      expect(run.out, endsWith('\nconfiguration errors: none\n'));
    });

    test('exits with 2 on a configuration error, names each error with its '
        'file and its key, and still prints the configuration in '
        'effect', () async {
      final run = await _config(fixtureProject('misconfigured_project'));

      expect(run.exitCode, 2);
      expect(run.err, isEmpty);
      expect(
        run.out,
        endsWith(
          '\nconfiguration errors:\n'
          '  analysis_options.yaml: assay.excluded: The `assay:` key has no '
          'key `excluded`. Its keys are `exclude`, `rules` and '
          '`cross_file`.\n'
          '  analysis_options.yaml: '
          'assay.rules.avoid_non_null_assertion.max: The rule '
          '`avoid_non_null_assertion` has no rule parameter named `max`.\n',
        ),
      );
      expect(
        run.out,
        startsWith(
          'options file: analysis_options.yaml\n'
          'preset: core, the development variant\n',
        ),
      );
      // The entries in error change nothing: the rule is on, and
      // `assay.exclude` has its default.
      expect(
        run.out,
        contains(
          '  avoid_non_null_assertion  blocking\n'
          '    exclude: []  (default)\n',
        ),
      );
      expect(run.out, contains('  assay.exclude: ["**/*.g.dart",'));
    });

    test('exits with 2 and names the error in an included file by that '
        'file', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: options/team.yaml\n',
        'options/team.yaml': '''
include: package:assay/core.yaml
assay:
  rules:
    avoid_dynamic: {allow_json_maps: sometimes}
''',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        endsWith(
          '\nconfiguration errors:\n'
          '  options/team.yaml: assay.rules.avoid_dynamic.allow_json_maps: '
          'The value has the wrong type: expected true or false.\n',
        ),
      );
      expect(run.out, contains('    allow_json_maps: true  (default)\n'));
    });

    test("exits with 2 on a plugins.assay entry in the project's own file "
        "over a preset's, and keeps the preset's rule map", () async {
      final project = await temporaryProject({
        'analysis_options.yaml': '''
include: package:assay/core.yaml
plugins:
  assay:
    path: ../assay
    diagnostics:
      avoid_dynamic: true
''',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(run.out, contains('\nrule map: package:assay/core.yaml\n'));
      expect(run.out, contains('  suppression_requires_justification  '));
      expect(run.out, contains('\n  analysis_options.yaml: plugins.assay: '));
    });

    test('exits with 2 on a plugins.assay entry in an included file that '
        "is not a preset over a preset's, names that file, and keeps the "
        "preset's rule map", () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: [package:assay/core.yaml, local.yaml]\n',
        'local.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
      });

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        startsWith(
          'options file: analysis_options.yaml\n'
          'preset: core\n'
          'rule map: package:assay/core.yaml\n',
        ),
      );
      expect(run.out, contains('\nrules on:\n  avoid_dynamic  blocking\n'));
      expect(
        run.out,
        endsWith(
          '\nconfiguration errors:\n'
          '  local.yaml: plugins.assay: This file is not a preset and '
          'replaces the entry of the adopted preset `core`, which drops its '
          'rule map. Remove it and tune assay under the `assay:` key.\n',
        ),
      );
    });

    test('exits with 2 in a project that adopts no preset: no rule is on, '
        'and the error points to `init`', () async {
      final project = await temporaryProject({'analysis_options.yaml': ''});

      final run = await _config(project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        startsWith(
          'options file: analysis_options.yaml\n'
          'preset: none\n'
          'rule map: none\n',
        ),
      );
      expect(run.out, contains('\nrules on: none\n'));
      expect(
        run.out,
        contains(
          '\nrules the rule map does not switch on:\n'
          '  avoid_dynamic  blocking\n',
        ),
      );
      expect(run.out, contains('dart run assay_cli:assay init'));
    });

    test('exits with 2 when it is given an argument', () async {
      final run = await _config(fixtureProject('clean_project'), ['lib']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('takes no argument'));
    });

    test('is listed among the commands of the program', () async {
      final run = await _run(['--help'], fixtureProject('clean_project'));

      expect(run.exitCode, 0);
      expect(run.out, contains('  config '));
    });
  });
}

typedef _Run = ({int exitCode, String out, String err});

/// Runs `config` with [arguments] in the project at [project].
Future<_Run> _config(String project, [List<String> arguments = const []]) =>
    _run(['config', ...arguments], project);

Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    workingDirectory: workingDirectory,
    out: out,
    err: err,
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
