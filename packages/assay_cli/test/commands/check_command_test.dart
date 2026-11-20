import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';

void main() {
  group('check, on a fixture project with violations,', () {
    late _Run run;

    setUpAll(() async {
      run = await _check('violating_project');
    });

    test('exits with 1', () {
      expect(run.exitCode, 1);
    });

    test('prints the violations by file and the summary line to standard '
        'output', () {
      expect(run.out, '''
lib/suppressed.dart
  14:14  blocking  avoid_non_null_assertion  The '!' operator throws at run time when the value is null.
         fix: Handle the null case: test for null, or use '??', '?.' or a null-check pattern.
  20:14  blocking  avoid_non_null_assertion  The '!' operator throws at run time when the value is null.
         fix: Handle the null case: test for null, or use '??', '?.' or a null-check pattern.

lib/violating.dart
  2:14  blocking  avoid_non_null_assertion  The '!' operator throws at run time when the value is null.
        fix: Handle the null case: test for null, or use '??', '?.' or a null-check pattern.

check of the project: fail. 3 blocking, 0 advisory; 5 files judged, 0 not judged; rules switched off: none.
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

    test('exits with 2 on a configuration error, and prints the file and '
        'the key of each error to standard error', () async {
      final run = await _check('misconfigured_project');

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err.trimRight().split('\n'), [
        'configuration error: analysis_options.yaml: assay.excluded: The '
            '`assay:` key has no key `excluded`. Its keys are `exclude`, '
            '`rules` and `cross_file`.',
        'configuration error: analysis_options.yaml: '
            'assay.rules.avoid_non_null_assertion.max: The rule '
            '`avoid_non_null_assertion` has no rule parameter named `max`.',
      ]);
    });

    test('exits with 2 in a directory that adopts no preset, and points to '
        '`init`', () async {
      final empty = await Directory.systemTemp.createTemp('assay_check_');
      addTearDown(() => empty.delete(recursive: true));

      final run = await _run(['check'], workingDirectory: empty.path);

      expect(run.exitCode, 2);
      expect(
        run.err,
        startsWith('configuration error: analysis_options.yaml: '),
      );
      expect(run.err, contains('dart run assay_cli:assay init'));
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

    test('exits with 3 when it cannot write a report', () async {
      final run = await _check(
        'clean_project',
        arguments: [
          '--reporter',
          'console:${p.join('no_such_directory', 'report.txt')}',
        ],
      );

      expect(run.exitCode, 3);
      expect(run.err, startsWith('assay could not run: '));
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
      expect(run.out, contains('dart run assay_cli:assay <command>'));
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
