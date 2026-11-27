import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/copied_code.dart';
import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('cross-file, on a project with an unused file and one that does '
      'not compile,', () {
    late String project;

    setUpAll(() async {
      project = await temporaryProject(_project);
    });

    test('runs every check and exits with 0, for the checks are advisory '
        'and a file that does not compile does not fail them', () async {
      final run = await _run(['cross-file'], project);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(titlesIn(run.out), [
        'assay cross-file',
        'Not judged',
        'Violations',
        'Checks',
        'ok PASS',
      ]);
      expect(rowsOfBox(run.out, 'assay cross-file'), [
        'Preset  strict (development variant)',
        'Checks  unused_code, unused_files, unused_l10n, unnecessary_nullable, '
            'duplicated_code',
        'Files   3',
      ]);
      expect(
        rowsOfBox(run.out, 'Not judged')[2],
        'lib/broken.dart  not judged * 1 compile error',
      );
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/unused.dart  1 violation',
        '!  1:1   unused_files  advisory',
      ]);
      expect(rowsOfBox(run.out, 'Checks').skip(2), [
        'unused_files  advisory      1',
        '  No entry point reaches this file through imports, exports or '
            'parts.',
        '  -> Delete the file if nothing needs it, or import it where it is '
            'used.',
      ]);
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 1 advisory * 1 of 3 files * 1 not judged',
      ]);
      expect(
        run.out,
        matches(
          RegExp(
            r'-\+\n'
            r'The cross-file pass read 4 Dart files and took \d+\.\d s\.\n$',
          ),
        ),
      );
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), 100);
    });

    test(
      'writes the result schema with the command cross-file, the '
      'checks it ran, the files the pass read and the time it took',
      () async {
        final run = await _run(['cross-file', '--reporter', 'json'], project);

        final result = jsonObject(jsonDecode(run.out));
        expect(run.exitCode, 0);
        expect(mismatches(result, readResultSchema()), isEmpty);
        expect(result['command'], 'cross-file');
        expect(result['scope'], 'project');
        expect(result['verdict'], 'pass');
        expect(result['failedBecause'], isEmpty);
        expect(jsonObject(result['summary'])['crossFile'], 1);
        final report = jsonObject(result['crossFileChecks']);
        expect(report['checks'], [
          {'name': 'unused_code', 'status': 'ran'},
          {'name': 'unused_files', 'status': 'ran'},
          {'name': 'unused_l10n', 'status': 'ran'},
          {'name': 'unnecessary_nullable', 'status': 'ran'},
          {'name': 'duplicated_code', 'status': 'ran'},
        ]);
        expect(report['filesRead'], 4);
        expect(jsonInt(report['milliseconds']), greaterThanOrEqualTo(0));
      },
    );

    test('runs the check it is given by name', () async {
      final run = await _run([
        'cross-file',
        'unused_files',
        '--reporter',
        'json',
      ], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 0);
      expect(jsonObject(result['crossFileChecks'])['checks'], [
        {'name': 'unused_files', 'status': 'ran'},
      ]);
      expect(
        jsonObjects(result['violations']).single['file'],
        'lib/unused.dart',
      );
    });

    test('ends with a usage error on a name that is not one of the '
        'checks', () async {
      final run = await _run(['cross-file', 'unused_filez'], project);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'assay has no cross-file check named `unused_filez`. The checks '
          'are: unused_code, unused_files, unused_l10n, unnecessary_nullable, '
          'duplicated_code.\n',
        ),
      );
    });

    test('writes the SARIF, GitLab and GitHub reports of check', () async {
      final run = await _run(['cross-file', '--reporter', 'github'], project);

      expect(run.exitCode, 0);
      expect(run.out, contains('::notice file=lib/unused.dart,line=1,col=1,'));
    });

    test('writes the Markdown report of check, with the checks that ran in '
        'the place of the rules', () async {
      final run = await _run(['cross-file', '--reporter', 'markdown'], project);

      expect(run.exitCode, 0);
      expect(run.out, startsWith('## assay cross-file: PASS\n'));
      expect(run.out, contains(' - 5 checks - '));
      expect(
        run.out,
        contains('| lib/unused.dart:1 | advisory | unused_files |'),
      );
    });

    test('is listed among the commands of the program', () async {
      final run = await _run(['--help'], project);

      expect(
        run.out,
        contains(
          '  cross-file      Runs the cross-file checks on the whole project.',
        ),
      );
    });
  });

  group('cross-file', () {
    test('runs no check that the configuration switches off, named or not, '
        'and says that it is switched off', () async {
      final project = await temporaryProject({
        ..._project,
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  cross_file:\n'
            '    unused_files: false\n',
      });

      final named = await _run([
        'cross-file',
        'unused_files',
        '--reporter',
        'json',
      ], project);
      final console = await _run(['cross-file'], project);

      final result = jsonObject(jsonDecode(named.out));
      expect(named.exitCode, 0);
      expect(result['violations'], isEmpty);
      expect(jsonObject(result['crossFileChecks'])['checks'], [
        {'name': 'unused_files', 'status': 'off'},
      ]);
      expect(rowsOfBox(console.out, 'assay cross-file'), [
        'Preset        strict (development variant)',
        'Checks        unused_code, unused_l10n, unnecessary_nullable, '
            'duplicated_code',
        'Files         3',
        'Switched off  unused_files',
      ]);
    });

    test('runs unused_code alone when it is named', () async {
      final project = await temporaryProject(_projectWithUnusedCode);

      final run = await _run([
        'cross-file',
        'unused_code',
        '--reporter',
        'json',
      ], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 0);
      expect(jsonObject(result['crossFileChecks'])['checks'], [
        {'name': 'unused_code', 'status': 'ran'},
      ]);
      expect(
        [
          for (final violation in jsonObjects(result['violations']))
            (violation['rule'], violation['file'], violation['message']),
        ],
        [
          (
            'unused_code',
            'lib/used.dart',
            'Nothing in the project refers to the function `unusedToo`.',
          ),
        ],
      );
    });

    test('runs no unused_code when the configuration switches it off, and '
        "places no result of it in a path that the check's own exclude "
        'covers', () async {
      Future<Map<String, Object?>> checksOf(String options) async {
        final project = await temporaryProject({
          ..._projectWithUnusedCode,
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'assay:\n'
              '  cross_file:\n'
              '$options',
        });
        final run = await _run(['cross-file', '--reporter', 'json'], project);
        final result = jsonObject(jsonDecode(run.out));
        return {
          'checks': jsonObject(result['crossFileChecks'])['checks'],
          'rules': {
            for (final violation in jsonObjects(result['violations']))
              violation['rule'],
          },
        };
      }

      expect(await checksOf('    unused_code: false\n'), {
        'checks': [
          {'name': 'unused_code', 'status': 'off'},
          {'name': 'unused_files', 'status': 'ran'},
          {'name': 'unused_l10n', 'status': 'ran'},
          {'name': 'unnecessary_nullable', 'status': 'ran'},
          {'name': 'duplicated_code', 'status': 'ran'},
        ],
        'rules': {'unused_files'},
      });
      expect(
        await checksOf('    unused_code:\n      exclude: ["lib/used.dart"]\n'),
        {
          'checks': [
            {'name': 'unused_code', 'status': 'ran'},
            {'name': 'unused_files', 'status': 'ran'},
            {'name': 'unused_l10n', 'status': 'ran'},
            {'name': 'unnecessary_nullable', 'status': 'ran'},
            {'name': 'duplicated_code', 'status': 'ran'},
          ],
          'rules': {'unused_files'},
        },
      );
    });

    test('runs unnecessary_nullable alone when it is named', () async {
      final project = await temporaryProject(_projectWithNullableParameter);

      final run = await _run([
        'cross-file',
        'unnecessary_nullable',
        '--reporter',
        'json',
      ], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 0);
      expect(jsonObject(result['crossFileChecks'])['checks'], [
        {'name': 'unnecessary_nullable', 'status': 'ran'},
      ]);
      expect(
        [
          for (final violation in jsonObjects(result['violations']))
            (violation['rule'], violation['file'], violation['message']),
        ],
        [
          (
            'unnecessary_nullable',
            'lib/used.dart',
            'The parameter `times` of the function `used` is nullable, but '
                'every call in the project passes it a value that cannot be '
                'null.',
          ),
        ],
      );
    });

    test('runs no unnecessary_nullable when the configuration switches it '
        "off, and places no result of it in a path that the check's own "
        'exclude covers', () async {
      Future<Map<String, Object?>> checksOf(String options) async {
        final project = await temporaryProject({
          ..._projectWithNullableParameter,
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'assay:\n'
              '  cross_file:\n'
              '$options',
        });
        final run = await _run(['cross-file', '--reporter', 'json'], project);
        final result = jsonObject(jsonDecode(run.out));
        return {
          'checks': jsonObject(result['crossFileChecks'])['checks'],
          'rules': {
            for (final violation in jsonObjects(result['violations']))
              violation['rule'],
          },
        };
      }

      expect(await checksOf('    unnecessary_nullable: false\n'), {
        'checks': [
          {'name': 'unused_code', 'status': 'ran'},
          {'name': 'unused_files', 'status': 'ran'},
          {'name': 'unused_l10n', 'status': 'ran'},
          {'name': 'unnecessary_nullable', 'status': 'off'},
          {'name': 'duplicated_code', 'status': 'ran'},
        ],
        'rules': {'unused_files'},
      });
      expect(
        await checksOf(
          '    unnecessary_nullable:\n      exclude: ["lib/used.dart"]\n',
        ),
        {
          'checks': [
            {'name': 'unused_code', 'status': 'ran'},
            {'name': 'unused_files', 'status': 'ran'},
            {'name': 'unused_l10n', 'status': 'ran'},
            {'name': 'unnecessary_nullable', 'status': 'ran'},
            {'name': 'duplicated_code', 'status': 'ran'},
          ],
          'rules': {'unused_files'},
        },
      );
    });

    test('runs duplicated_code alone when it is named, and prints each '
        'region with the places of the other copies', () async {
      final project = await projectWithCopies({
        'lib/screens/home.dart': summaryLibrary('homeSummary'),
        'lib/screens/detail.dart': summaryLibrary('detailSummary'),
      });

      final run = await _run(['cross-file', 'duplicated_code'], project);

      expect(run.exitCode, 0, reason: run.err);
      expect(
        rowsOfBox(run.out, 'assay cross-file')[1],
        'Checks  duplicated_code',
      );
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/screens/detail.dart  1 violation',
        '!  4:21  duplicated_code  advisory',
        '         This block of 29 lines is duplicated at '
            'lib/screens/home.dart:4-32.',
        '',
        'lib/screens/home.dart  1 violation',
        '!  4:19  duplicated_code  advisory',
        '         This block of 29 lines is duplicated at '
            'lib/screens/detail.dart:4-32.',
      ]);
      expect(rowsOfBox(run.out, 'Checks').skip(2), [
        'duplicated_code  advisory      2',
        '  -> Move the shared code into one function, widget or class, and '
            'use it from each place.',
      ]);
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 2 advisory * 2 of 3 files',
      ]);
    });

    test('exits with 2 and runs nothing on a configuration error', () async {
      final project = await temporaryProject({
        ..._project,
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            '\n'
            'assay:\n'
            '  cross_file:\n'
            '    unused_cod: false\n',
      });

      final run = await _run(['cross-file', '--reporter', 'json'], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 2);
      expect(result['failedBecause'], ['configuration_error']);
      expect(result['files'], isEmpty);
      expect(result['violations'], isEmpty);
    });

    test('reports a check that throws as failed, with what it threw, and '
        'runs the other checks all the same', () async {
      final root = await temporaryProject(_project);
      final project = Project(root);
      addTearDown(project.dispose);

      final result = await CrossFileChecks(
        Engine(rules: ruleRegistry),
        analyses: const [_Throws(), UnusedFiles()],
      ).run(project, project.readConfiguration(ruleRegistry));

      final [failed, ran] =
          result.crossFile?.checks ?? const <CrossFileCheckOutcome>[];
      expect(failed.name, 'unused_code');
      expect(failed.status, CrossFileCheckStatus.failed);
      expect(
        failed.failure,
        'The check failed with `Bad state: The check broke.`. That is a '
        'defect of the check, not of the project.',
      );
      expect(ran.status, CrossFileCheckStatus.ran);
      expect(
        [for (final violation in result.violations) violation.file],
        ['lib/unused.dart'],
      );
      final text = const ConsoleReporter().report(result);
      expect(
        boxesIn(
          text,
        ).firstWhere((box) => box.title == 'Checks that failed').right,
        '1',
      );
      expect(rowsOfBox(text, 'Checks that failed'), [
        'x unused_code',
        '  The check failed with `Bad state: The check broke.`. That is a '
            'defect of the check, not of the',
        '  project.',
      ]);
    });
  });
}

/// A project with a program, a file the program reaches, one that nothing
/// reaches and one that does not compile.
final Map<String, String> _project = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'analysis_options.yaml': 'include: ${developmentVariantAddress('strict')}\n',
  'bin/main.dart':
      "import 'package:temporary_project/used.dart';\n\n"
      'void main() => used();\n',
  'lib/used.dart': 'void used() {}\n',
  'lib/unused.dart': 'void unused() {}\n',
  'lib/broken.dart': "int broken() => 'not a number';\n",
};

/// [_project] with a function in a file the program reaches that nothing
/// refers to.
final Map<String, String> _projectWithUnusedCode = {
  ..._project,
  'lib/used.dart': 'void used() {}\n\nvoid unusedToo() {}\n',
};

/// [_project] with a parameter declared nullable to which the one call
/// passes a value that cannot be null.
final Map<String, String> _projectWithNullableParameter = {
  ..._project,
  'bin/main.dart':
      "import 'package:temporary_project/used.dart';\n\n"
      'void main() => used(1);\n',
  'lib/used.dart': 'void used(int? times) {}\n',
};

/// A check that throws whatever the project holds.
final class _Throws implements CrossFileAnalysis {
  const _Throws();

  @override
  CrossFileCheck get check => CrossFileCheck.unusedCode;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) =>
      throw StateError('The check broke.');
}

typedef _Run = ({int exitCode, String out, String err});

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(workingDirectory: workingDirectory, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
