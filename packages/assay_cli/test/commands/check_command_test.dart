import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/temporary_project.dart';

void main() {
  group('check, on a fixture project with violations,', () {
    late _Run run;

    setUpAll(() async {
      run = await _check('violating_project');
    });

    test('exits with 1', () {
      expect(run.exitCode, 1);
    });

    // The fixture adopts the core preset, so every blocking rule judges it:
    // its two suppressions without a justification are violations beside
    // the three uses of the '!' operator that no suppression hides.
    test('prints the violations by file and the summary line to standard '
        'output', () {
      const unjustified =
          'This suppression has no justification: the line directly above '
          'it is not a plain comment that says why it is needed.';
      const justify =
          'fix: Fix what the suppression hides and delete it, or write the '
          "reason in a '//' comment on the line directly above the "
          'suppression (above the code line, when the suppression ends '
          'one); each suppression needs its own.';
      expect(run.out, '''
lib/suppressed.dart
  8:24   blocking  suppression_requires_justification  $unjustified
         $justify
  14:14  blocking  avoid_non_null_assertion  The '!' operator throws at run time when the value is null.
         fix: Handle the null case: test for null, or use '??', '?.' or a null-check pattern.
  18:3   blocking  suppression_requires_justification  $unjustified
         $justify
  20:14  blocking  avoid_non_null_assertion  The '!' operator throws at run time when the value is null.
         fix: Handle the null case: test for null, or use '??', '?.' or a null-check pattern.

lib/violating.dart
  2:14  blocking  avoid_non_null_assertion  The '!' operator throws at run time when the value is null.
        fix: Handle the null case: test for null, or use '??', '?.' or a null-check pattern.

check of the project: fail. 5 blocking, 0 advisory; 5 files judged, 0 not judged; rules switched off: none.
''');
      expect(run.err, isEmpty);
    });
  });

  group('check', () {
    test('exits with 0 on a clean project', () async {
      final run = await _check('clean_project');

      expect(run.exitCode, 0);
      expect(
        run.out,
        'check of the project: pass. 0 blocking, 0 advisory; 1 file judged, '
        '0 not judged; rules switched off: none.\n',
      );
      expect(run.err, isEmpty);
    });

    test('exits with 1 on a file that does not compile, and reports it as '
        'not judged', () async {
      final run = await _check('broken_project');

      expect(run.exitCode, 1);
      expect(
        run.out,
        startsWith(
          'lib/broken.dart: not judged, it does not compile\n'
          '  2:22  compile error  invalid_assignment  ',
        ),
      );
      expect(run.out, isNot(contains('avoid_non_null_assertion')));
      expect(
        run.out,
        endsWith(
          'check of the project: fail. 0 blocking, 0 advisory; 1 file '
          'judged, 1 not judged; rules switched off: none.\n',
        ),
      );
    });

    test('exits with 1 on a file whose compile errors a justified '
        'suppression names, and reports it as not judged', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
        'lib/broken.dart': '''
// The generator is not run in this checkout.
// ignore_for_file: undefined_identifier, undefined_function, return_of_invalid_type
int total() => missingValue + computeRest();
String name() => 42;
''',
      });

      final run = await _run(['check'], workingDirectory: project);

      expect(run.exitCode, 1);
      expect(
        run.out,
        startsWith(
          'lib/broken.dart: not judged, it does not compile\n'
          '  3:16  compile error  undefined_identifier  ',
        ),
      );
      expect(
        run.out,
        contains('\n  3:31  compile error  undefined_function  '),
      );
      expect(
        run.out,
        contains('\n  4:18  compile error  return_of_invalid_type  '),
      );
      expect(
        run.out,
        endsWith(
          'check of the project: fail. 0 blocking, 0 advisory; 0 files '
          'judged, 1 not judged; rules switched off: none.\n',
        ),
      );
    });

    test('exits with 2 on a configuration error, judges nothing and prints '
        'the file and the key of each error in its report', () async {
      final run = await _check('misconfigured_project');

      expect(run.exitCode, 2);
      expect(run.out.trimRight().split('\n'), [
        'configuration error: analysis_options.yaml: assay.excluded: The '
            '`assay:` key has no key `excluded`. Its keys are `exclude`, '
            '`rules` and `cross_file`.',
        'configuration error: analysis_options.yaml: '
            'assay.rules.avoid_non_null_assertion.max: The rule '
            '`avoid_non_null_assertion` has no rule parameter named `max`.',
        '',
        'check of the project: fail. 2 configuration errors, so nothing was '
            'judged.',
      ]);
      expect(run.err, isEmpty);
    });

    test('exits with 2 and judges nothing when an included file that is '
        "not a preset replaces the preset's rule map", () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: [package:assay_lints/core.yaml, local.yaml]\n',
        'local.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
        'lib/violating.dart': 'dynamic value = 1;\n',
      });

      final run = await _run(['check'], workingDirectory: project);

      expect(run.exitCode, 2);
      expect(
        run.out,
        startsWith('configuration error: local.yaml: plugins.assay: '),
      );
      expect(
        run.out,
        endsWith(
          '\ncheck of the project: fail. 1 configuration error, so nothing '
          'was judged.\n',
        ),
      );
    });

    test('exits with 2 and judges nothing when a hand-written file that is '
        "named like a preset replaces the preset's rule map", () async {
      for (final preset in [
        'package:assay_lints/core.yaml',
        developmentVariantAddress('core'),
      ]) {
        final project = await temporaryProject({
          'analysis_options.yaml': 'include: [$preset, config/core.yaml]\n',
          'config/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
          'lib/violating.dart': 'dynamic value = 1;\n',
        });

        final run = await _run(['check'], workingDirectory: project);

        expect(run.exitCode, 2, reason: preset);
        expect(
          run.out,
          startsWith('configuration error: config/core.yaml: plugins.assay: '),
          reason: preset,
        );
        expect(
          run.out,
          endsWith(
            '\ncheck of the project: fail. 1 configuration error, so nothing '
            'was judged.\n',
          ),
          reason: preset,
        );
      }
    });

    test('exits with 2 and judges nothing when a file that is not a preset '
        'carries the plugins.assay entry and no preset is adopted', () async {
      const entry = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
      avoid_non_null_assertion: true
''';
      final ownFile = await temporaryProject({
        'analysis_options.yaml': entry,
        'lib/violating.dart': 'dynamic value = 1;\n',
      });
      final includedFile = await temporaryProject({
        'analysis_options.yaml': 'include: local.yaml\n',
        'local.yaml': entry,
        'lib/violating.dart': 'dynamic value = 1;\n',
      });

      final own = await _run(['check'], workingDirectory: ownFile);
      final included = await _run(['check'], workingDirectory: includedFile);

      expect(own.exitCode, 2);
      expect(
        own.out,
        startsWith(
          'configuration error: analysis_options.yaml: plugins.assay: ',
        ),
      );
      expect(included.exitCode, 2);
      expect(
        included.out,
        startsWith('configuration error: local.yaml: plugins.assay: '),
      );
      for (final run in [own, included]) {
        expect(run.out, contains('`include: package:assay_lints/core.yaml`'));
        expect(run.out, contains('`assay:` key'));
        expect(
          run.out,
          endsWith(
            '\ncheck of the project: fail. 1 configuration error, so nothing '
            'was judged.\n',
          ),
        );
      }
    });

    test('exits with 2 in a directory that adopts no preset, and points to '
        '`init`', () async {
      final empty = await Directory.systemTemp.createTemp('assay_check_');
      addTearDown(() => empty.delete(recursive: true));

      final run = await _run(['check'], workingDirectory: empty.path);

      expect(run.exitCode, 2);
      expect(
        run.out,
        startsWith('configuration error: analysis_options.yaml: '),
      );
      expect(run.out, contains('Run `assay init` to adopt a preset.'));
      expect(run.err, isEmpty);
    });

    test('judges only the paths it is given, and names that scope', () async {
      final run = await _check(
        'violating_project',
        arguments: ['lib/clean.dart', 'lib/interop'],
      );

      expect(run.exitCode, 0);
      expect(
        run.out,
        'check of the given paths: pass. 0 blocking, 0 advisory; 2 files '
        'judged, 0 not judged; rules switched off: none.\n',
      );
    });

    test('judges a file in a directory whose name starts with a dot when '
        'it is given the path of the file', () async {
      final run = await _check(
        'dot_directory_project',
        arguments: ['lib/.impl/hidden.dart'],
      );

      expect(run.exitCode, 1);
      expect(run.out, startsWith('lib/.impl/hidden.dart\n  2:9   blocking  '));
      expect(
        run.out,
        endsWith(
          'check of the given paths: fail. 2 blocking, 0 advisory; 1 file '
          'judged, 0 not judged; rules switched off: none.\n',
        ),
      );
    });

    test('judges nothing, and passes, when it is given a path in a '
        'directory directly under the project root whose name starts with '
        'a dot', () async {
      for (final path in ['.history', '.history/lib/main_20261120.dart']) {
        final run = await _check('dot_directory_project', arguments: [path]);

        expect(run.exitCode, 0, reason: path);
        expect(
          run.out,
          'check of the given paths: pass. 0 blocking, 0 advisory; 0 files '
          'judged, 0 not judged; rules switched off: none.\n',
          reason: path,
        );
      }
    });

    test('exits with 2 on a path that does not exist', () async {
      final run = await _check(
        'violating_project',
        arguments: ['lib/missing.dart'],
      );

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('lib/missing.dart'));
    });

    test('exits with 2 on a path outside the project', () async {
      final run = await _check('violating_project', arguments: ['..']);

      expect(run.exitCode, 2);
      expect(run.err, contains('outside the project'));
    });

    test('exits with 3 when it cannot write a report file, names the path '
        'and the cause, and still shows the verdict', () async {
      // The path is one of a directory, which no file can be written at.
      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json:lib'],
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      final [failure, verdict] = run.err.trimRight().split('\n');
      expect(
        failure,
        allOf(
          startsWith('assay could not write the report to `lib`: '),
          hasLength(greaterThan(46)),
        ),
      );
      expect(
        verdict,
        'check of the project: fail. 5 blocking, 0 advisory; 5 files judged, '
        '0 not judged; rules switched off: none.',
      );
    });
  });

  group('the --reporter option', () {
    late Directory reports;

    setUp(() async {
      reports = await Directory.systemTemp.createTemp('assay_reports_');
    });

    tearDown(() => reports.delete(recursive: true));

    test('writes the console report to a file when it names one', () async {
      final file = p.join(reports.path, 'report.txt');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'console:$file'],
      );

      expect(run.exitCode, 1);
      expect(run.out, isEmpty);
      expect(
        File(file).readAsStringSync(),
        (await _check('violating_project')).out,
      );
    });

    test('is repeatable: every report is written', () async {
      final first = p.join(reports.path, 'first.txt');
      final second = p.join(reports.path, 'second.txt');

      final run = await _check(
        'clean_project',
        arguments: [
          '--reporter=console',
          '--reporter=console:$first',
          '--reporter=console:$second',
        ],
      );

      expect(run.exitCode, 0);
      expect(run.out, startsWith('check of the project: pass.'));
      expect(File(first).readAsStringSync(), run.out);
      expect(File(second).readAsStringSync(), run.out);
    });

    test('exits with 2 on a reporter that does not exist', () async {
      final run = await _check(
        'clean_project',
        arguments: ['--reporter', 'teletype'],
      );

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('teletype'));
    });

    test('colours the console report on a terminal only', () async {
      final file = p.join(reports.path, 'report.txt');

      final piped = await _check('violating_project');
      final onTerminal = await _check(
        'violating_project',
        arguments: ['--reporter', 'console', '--reporter', 'console:$file'],
        outIsTerminal: true,
      );

      expect(piped.out, isNot(contains('\x1B')));
      expect(onTerminal.out, contains('\x1B[31mblocking\x1B[0m'));
      expect(File(file).readAsStringSync(), piped.out);
    });
  });

  group('check, asked for the JSON reporter on a fixture project with '
      'violations,', () {
    late _Run run;
    late Map<String, Object?> result;

    setUpAll(() async {
      run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json'],
      );
      result = jsonDecode(run.out) as Map<String, Object?>;
    });

    test('exits with 1 and writes nothing but the result to standard '
        'output', () {
      expect(run.exitCode, 1);
      expect(run.err, isEmpty);
    });

    test('writes a result that matches the description of schema version '
        '1', () {
      expect(result['schema'], 'assay.result/1');
      expect(mismatches(result, readResultSchema()), isEmpty);
    });

    test('writes the tool, the command, the scope, the verdict and the '
        'configuration', () {
      expect(result['tool'], {'name': 'assay', 'version': assayVersion});
      expect(result['command'], 'check');
      expect(result['scope'], 'project');
      expect(result['verdict'], 'fail');
      expect(result['failedBecause'], ['blocking_violation']);
      expect(result['config'], {
        'optionsFile': 'analysis_options.yaml',
        'preset': 'core',
        'rulesOff': <Object?>[],
        'errors': <Object?>[],
      });
    });

    test('writes the counts and the files with their status', () {
      expect(result['summary'], {
        'filesJudged': 5,
        'filesNotJudged': 0,
        'blocking': 5,
        'advisory': 0,
        'newSuppressions': 0,
        'inBaseline': 0,
        'crossFile': 0,
      });
      expect(result['files'], [
        for (final path in [
          'lib/clean.dart',
          'lib/interop/ffi.dart',
          'lib/suppressed.dart',
          'lib/suppressed_for_file.dart',
          'lib/violating.dart',
        ])
          {'path': path, 'changed': false, 'status': 'judged'},
      ]);
      expect(result['compileErrors'], isEmpty);
    });

    test('writes every violation with its fingerprint', () {
      Map<String, Object?> nonNullAssertion(
        String file,
        int line,
        String fingerprint,
      ) => {
        'rule': 'avoid_non_null_assertion',
        'source': 'assay',
        'tier': 'blocking',
        'file': file,
        'range': {
          'startLine': line,
          'startColumn': 14,
          'endLine': line,
          'endColumn': 15,
        },
        'message':
            "The '!' operator throws at run time when the value is null.",
        'howToFix':
            "Handle the null case: test for null, or use '??', '?.' or a "
            'null-check pattern.',
        'fingerprint': fingerprint,
        'baseline': null,
        'fixAvailable': false,
      };
      Map<String, Object?> unjustifiedSuppression(
        int line,
        int startColumn,
        int endColumn,
        String fingerprint,
      ) => {
        'rule': 'suppression_requires_justification',
        'source': 'assay',
        'tier': 'blocking',
        'file': 'lib/suppressed.dart',
        'range': {
          'startLine': line,
          'startColumn': startColumn,
          'endLine': line,
          'endColumn': endColumn,
        },
        'message':
            'This suppression has no justification: the line directly above '
            'it is not a plain comment that says why it is needed.',
        'howToFix':
            'Fix what the suppression hides and delete it, or write the '
            "reason in a '//' comment on the line directly above the "
            'suppression (above the code line, when the suppression ends '
            'one); each suppression needs its own.',
        'fingerprint': fingerprint,
        'baseline': null,
        'fixAvailable': false,
      };

      // The fingerprints were computed outside assay, from the rule, the
      // file, the text of the line and the ordinal: the line
      // `return text!.length;` for the '!' operator, and for a suppression
      // the line its comment is on. `lib/suppressed.dart` has that line a
      // first time on line 4, where a suppression hides the violation; the
      // hidden violation is counted, so the two below are the second and
      // the third.
      expect(result['violations'], [
        unjustifiedSuppression(
          8,
          24,
          65,
          'a6cebd42dec632ed4533f32b66433f1d1e44140ebe63cbcd92c11c0e6d4b205b',
        ),
        nonNullAssertion(
          'lib/suppressed.dart',
          14,
          '73b9a786e4c3888914c0951999ace46189108c93abb9618cba6313c9b6f4b753',
        ),
        unjustifiedSuppression(
          18,
          3,
          44,
          '8a7f5d7a3763362a69163fc284613ee14f2ed2365f5a4c71d7256b597284ece9',
        ),
        nonNullAssertion(
          'lib/suppressed.dart',
          20,
          '93124960792189e365701cb56cbe47c89e349863f68fd8a9429fb5a5fcaff46c',
        ),
        nonNullAssertion(
          'lib/violating.dart',
          2,
          'c2213049c32c7582e1d6c4db6b0abb2873f57c7b050b5dba52c6a8954faae04b',
        ),
      ]);
    });

    test('writes every suppression', () {
      expect(result['suppressions'], [
        for (final (line, code, justified) in [
          (3, 'assay/avoid_non_null_assertion', true),
          (8, 'assay/avoid_non_null_assertion', false),
          (13, 'avoid_non_null_assertion', true),
          (18, 'assay/avoid_non_null_assertion', false),
        ])
          {
            'file': 'lib/suppressed.dart',
            'line': line,
            'scope': 'line',
            'codes': [code],
            'justified': justified,
            'new': false,
          },
        {
          'file': 'lib/suppressed_for_file.dart',
          'line': 2,
          'scope': 'file',
          'codes': ['assay/avoid_non_null_assertion'],
          'justified': true,
          'new': false,
        },
      ]);
      expect(result['configurationChanges'], isEmpty);
    });
  });

  group('check, asked for the JSON reporter,', () {
    late Directory reports;

    setUp(() async {
      reports = await Directory.systemTemp.createTemp('assay_reports_');
    });

    tearDown(() => reports.delete(recursive: true));

    test('writes a passing result for a clean project', () async {
      final run = await _check(
        'clean_project',
        arguments: ['--reporter', 'json'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 0);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['verdict'], 'pass');
      expect(result['failedBecause'], isEmpty);
      expect(result['violations'], isEmpty);
    });

    test('writes the compile errors of a file that is not judged', () async {
      final run = await _check(
        'broken_project',
        arguments: ['--reporter', 'json'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 1);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['failedBecause'], ['compile_error']);
      expect(result['files'], [
        {'path': 'lib/broken.dart', 'changed': false, 'status': 'not_judged'},
        {'path': 'lib/fine.dart', 'changed': false, 'status': 'judged'},
      ]);
      expect(result['compileErrors'], [
        {
          'file': 'lib/broken.dart',
          'range': {
            'startLine': 2,
            'startColumn': 22,
            'endLine': 2,
            'endColumn': 36,
          },
          'code': 'invalid_assignment',
          'message': contains("can't be assigned"),
        },
      ]);
    });

    test('exits with 2 on a configuration error, and writes a result that '
        'fails because of it and names each error', () async {
      final run = await _check(
        'misconfigured_project',
        arguments: ['--reporter', 'json'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 2);
      expect(run.err, isEmpty);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['verdict'], 'fail');
      expect(result['failedBecause'], ['configuration_error']);
      expect(result['files'], isEmpty);
      expect(result['violations'], isEmpty);
      expect((result['config']! as Map<String, Object?>)['errors'], [
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.excluded',
          'message':
              'The `assay:` key has no key `excluded`. Its keys are '
              '`exclude`, `rules` and `cross_file`.',
        },
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.rules.avoid_non_null_assertion.max',
          'message':
              'The rule `avoid_non_null_assertion` has no rule parameter '
              'named `max`.',
        },
      ]);
    });

    test('names the scope of the paths it is given', () async {
      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json', 'lib/violating.dart'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 1);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['scope'], 'paths');
      expect(result['files'], hasLength(1));
    });

    test('writes the result to a file when the option names one', () async {
      final file = p.join(reports.path, 'result.json');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json:$file'],
      );

      expect(run.exitCode, 1);
      expect(run.out, isEmpty);
      expect(
        File(file).readAsStringSync(),
        (await _check(
          'violating_project',
          arguments: ['--reporter', 'json'],
        )).out,
      );
    });

    test('creates the directory of a report file where it does not exist, '
        'every missing one above it too, and exits with the code of the '
        'verdict', () async {
      final file = p.join(reports.path, 'nodir', 'deeper', 'result.json');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json:$file'],
      );

      expect(run.exitCode, 1);
      expect(run.out, isEmpty);
      expect(run.err, isEmpty);
      expect(
        File(file).readAsStringSync(),
        (await _check(
          'violating_project',
          arguments: ['--reporter', 'json'],
        )).out,
      );
    });

    test('creates the directory of a report file that is named relative '
        'to the project root', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
        'lib/clean.dart': 'int one() => 1;\n',
      });

      final run = await _run([
        'check',
        '--reporter',
        'json:nodir/out.json',
      ], workingDirectory: project);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      final result =
          jsonDecode(
                File(p.join(project, 'nodir', 'out.json')).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(result['verdict'], 'pass');
    });

    test('still writes the other reports when one report file cannot be '
        'written, and exits with 3', () async {
      final file = p.join(reports.path, 'result.json');
      final after = p.join(reports.path, 'after.json');
      // A file stands where the directory of this report would have to be.
      final blocked = p.join(file, 'report.txt');

      final run = await _check(
        'violating_project',
        arguments: [
          '--reporter',
          'console',
          '--reporter',
          'json:$file',
          '--reporter',
          'console:$blocked',
          '--reporter',
          'json:$after',
        ],
      );

      expect(run.exitCode, 3);
      expect(run.out, (await _check('violating_project')).out);
      expect(
        run.err,
        startsWith('assay could not write the report to `$blocked`: '),
      );
      expect(
        run.err,
        endsWith(
          '\ncheck of the project: fail. 5 blocking, 0 advisory; 5 files '
          'judged, 0 not judged; rules switched off: none.\n',
        ),
      );
      for (final written in [file, after]) {
        final result =
            jsonDecode(File(written).readAsStringSync())
                as Map<String, Object?>;
        expect(result['verdict'], 'fail', reason: written);
      }
    });

    test('runs beside the console reporter in one call', () async {
      final file = p.join(reports.path, 'result.json');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'console', '--reporter', 'json:$file'],
      );
      final result =
          jsonDecode(File(file).readAsStringSync()) as Map<String, Object?>;

      expect(run.exitCode, 1);
      expect(run.out, (await _check('violating_project')).out);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['violations'], hasLength(5));
    });
  });

  group('the command-line program', () {
    test('exits with 2 on a command it does not have', () async {
      final run = await _run([
        'inspect',
      ], workingDirectory: fixtureProject('clean_project'));

      expect(run.exitCode, 2);
      expect(run.err, contains('inspect'));
    });

    test('exits with 2 on an option a command does not have', () async {
      final run = await _check('clean_project', arguments: ['--loud']);

      expect(run.exitCode, 2);
      expect(run.err, contains('loud'));
    });

    test('prints its commands and exits with 0 when asked for help', () async {
      final run = await _run([
        '--help',
      ], workingDirectory: fixtureProject('clean_project'));

      expect(run.exitCode, 0);
      expect(run.out, contains('Usage: assay <command> [arguments]'));
      expect(run.out, contains('check'));
      expect(run.err, isEmpty);
    });
  });
}

typedef _Run = ({int exitCode, String out, String err});

/// Runs `check` with [arguments] in the fixture project named [fixture].
Future<_Run> _check(
  String fixture, {
  List<String> arguments = const [],
  bool outIsTerminal = false,
}) => _run(
  ['check', ...arguments],
  workingDirectory: fixtureProject(fixture),
  outIsTerminal: outIsTerminal,
);

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(
  List<String> arguments, {
  required String workingDirectory,
  bool outIsTerminal = false,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    workingDirectory: workingDirectory,
    out: out,
    err: err,
    outIsTerminal: outIsTerminal,
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
