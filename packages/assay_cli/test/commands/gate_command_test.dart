/// The command `gate` with assay's own engine for real and a standard
/// analysis command that is recorded: what the command judges in each
/// scope, what it writes and what it exits with. The same command with the
/// real standard analysis command is in `gate_command_fixture_test.dart`.
library;

import 'dart:async';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/json_schema.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/violations.dart';

const _projectReport = '.dart_tool/assay/reports/gate-project.txt';

/// A project with a blocking violation of a rule of assay in
/// `lib/violating.dart` and none in `lib/clean.dart`, with [files] added or
/// in place of those.
Future<String> _project([Map<String, String> files = const {}]) =>
    temporaryProject({
      ...publishablePackage,
      'analysis_options.yaml': adoptsCore,
      'lib/violating.dart': assertion,
      'lib/clean.dart': 'int one() => 1;\n',
      ...files,
    });

void main() {
  group('gate, with no scope named,', () {
    test('judges the whole project: it fails on a blocking violation of a '
        'rule of assay with the exit code 1, and its result names the '
        'command, the scope, the verdict, why it fails, the message and the '
        'path of the full report', () async {
      final root = await _project();

      final run = await runGate(root, ['--reporter', 'json']);

      expect(run.exitCode, 1);
      expect(run.err, isEmpty);
      expect(run.result, containsPair('command', 'gate'));
      expect(run.result, containsPair('scope', 'project'));
      expect(run.result, containsPair('verdict', 'fail'));
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(run.result, containsPair('report', {'path': _projectReport}));
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/violating.dart:1:35',
      ]);
      expect(filesOf(run.result), [
        'lib/clean.dart judged',
        'lib/violating.dart judged',
      ]);
    });

    test(
      'passes with the exit code 0 on a project without a violation',
      () async {
        final root = await _project({'lib/violating.dart': assertionFixed});

        final run = await runGate(root, ['--reporter', 'json']);

        expect(run.exitCode, 0);
        expect(run.result, containsPair('verdict', 'pass'));
        expect(run.result, containsPair('failedBecause', isEmpty));
      },
    );

    test('is the same judgement as with --scope project', () async {
      final root = await _project();

      final named = await runGate(root, [
        '--scope',
        'project',
        '--reporter',
        'json',
      ]);
      final byDefault = await runGate(root, ['--reporter', 'json']);

      expect(named.exitCode, 1);
      expect(named.out, byDefault.out);
    });

    test('writes a result that the result schema accepts', () async {
      final root = await _project();

      final run = await runGate(root, ['--reporter', 'json']);

      expect(mismatches(run.result, readResultSchema()), isEmpty);
    });
  });

  group('gate judges with two engines:', () {
    test('it runs the standard analysis command once, on the whole project '
        'in the project judgement', () async {
      final root = await _project();
      final analysis = RecordedRuns(stdout: reportOf(const []));

      await runGate(root, [], setup: RunSetup(analysis: analysis));

      expect(analysis.calls, hasLength(1));
      expect(analysis.calls.single.arguments, ['analyze', '--format=json']);
      expect(analysis.calls.single.directory, root);
    });

    test("it takes the violations of assay's rules from assay's own engine "
        'and adds what the second engine returns: a blocking SDK lint '
        'fails the gate, an advisory one is reported and does not', () async {
      final root = await _project({
        'lib/violating.dart': assertionFixed,
        'lib/lints.dart': 'const greeting = "hello";\nint two() => 2;\n',
      });
      final file = p.join(root, 'lib', 'lints.dart');
      final advisoryOnly = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: file,
            at: rangeAt(1, 18, 2),
          ),
        ]),
        exitCode: 1,
      );
      final withBlocking = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: file,
            at: rangeAt(1, 18, 2),
          ),
          diagnostic(
            code: 'unawaited_futures',
            file: file,
            severity: 'WARNING',
            at: rangeAt(2, 1, 2),
          ),
        ]),
        exitCode: 2,
      );

      final advisory = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(analysis: advisoryOnly));
      final blocking = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(analysis: withBlocking));

      expect(advisory.exitCode, 0);
      expect(violationsOf(advisory.result), [
        'advisory sdk prefer_single_quotes lib/lints.dart:1:18',
      ]);
      expect(blocking.exitCode, 1);
      expect(
        blocking.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(violationsOf(blocking.result), [
        'advisory sdk prefer_single_quotes lib/lints.dart:1:18',
        'blocking sdk unawaited_futures lib/lints.dart:2:1',
      ]);
    });

    test('it fails on an advisory SDK lint where assay.gate.fail_on_advisory '
        'is true, with a result of the result schema, and says so in the '
        'console report', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  gate:\n    fail_on_advisory: true\n',
        'lib/violating.dart': assertionFixed,
        'lib/lints.dart': 'const greeting = "hello";\n',
      });
      RecordedRuns advisoryOnly() => RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: p.join(root, 'lib', 'lints.dart'),
            at: rangeAt(1, 18, 2),
          ),
        ]),
        exitCode: 1,
      );

      final json = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(analysis: advisoryOnly()));
      final console = await runGate(
        root,
        [],
        setup: RunSetup(analysis: advisoryOnly()),
      );

      expect(json.exitCode, 1);
      expect(
        json.result,
        containsPair('failedBecause', ['advisory_violation']),
      );
      expect(violationsOf(json.result), [
        'advisory sdk prefer_single_quotes lib/lints.dart:1:18',
      ]);
      expect(mismatches(json.result, readResultSchema()), isEmpty);
      expect(console.exitCode, 1);
      expect(
        rowsOfBox(console.out, 'x FAIL').join(' '),
        contains(
          'The project sets `assay.gate.fail_on_advisory`: its advisory '
          'violations fail the gate as',
        ),
      );
    });

    test("it reports a violation of a rule of assay once, from assay's own "
        'engine, also when the standard analysis command reports it '
        'too', () async {
      final root = await _project();
      final analysis = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'avoid_non_null_assertion',
            file: p.join(root, 'lib', 'violating.dart'),
            severity: 'WARNING',
            at: rangeAt(1, 35, 2),
          ),
        ]),
        exitCode: 2,
      );

      final run = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(analysis: analysis));

      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/violating.dart:1:35',
      ]);
    });

    test('a file that does not compile is not judged: its compile error is '
        'reported once although both engines report it, no violation is '
        'reported in it, and the gate fails', () async {
      final root = await _project({
        'lib/broken.dart': '$doesNotCompile$assertion',
        'lib/violating.dart': assertionFixed,
      });
      final broken = p.join(root, 'lib', 'broken.dart');
      final analysis = RecordedRuns(
        stdout: reportOf([
          {
            ...diagnostic(
              code: 'expected_token',
              file: broken,
              severity: 'ERROR',
              at: rangeAt(2, 10, 11),
            ),
            'problemMessage': "Expected to find ';'.",
          },
          // What the standard analysis command reports in a file that does
          // not compile is dropped like the rest.
          diagnostic(
            code: 'unawaited_futures',
            file: broken,
            severity: 'WARNING',
            at: rangeAt(4, 1, 2),
          ),
        ]),
        exitCode: 3,
      );

      final run = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), contains('lib/broken.dart not_judged'));
      expect(run.result?['compileErrors'], [
        {
          'file': 'lib/broken.dart',
          'range': {
            'startLine': 2,
            'startColumn': 10,
            'endLine': 2,
            'endColumn': 11,
          },
          'code': 'expected_token',
          'message': "Expected to find ';'.",
        },
      ]);
      expect(violationsOf(run.result), isEmpty);
    });

    test('it runs them side by side: the standard analysis command is '
        "started before assay's own engine has judged, and assay's own "
        'engine judges while the command runs, so the wait is the longer of '
        'the two and not the sum', () async {
      final ownEngineJudged = Completer<void>();
      final rules = RuleRegistry([
        const AvoidNonNullAssertion(),
        _SaysWhenItJudged(ownEngineJudged),
      ]);
      final root = await _project({
        ...presetPackageWith(rules),
        'lib/violating.dart': assertion,
      });
      var startedFirst = false;

      final run = await runGate(
        root,
        ['--reporter', 'json'],
        setup: RunSetup(
          rules: rules,
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            run: (executable, arguments, {required workingDirectory}) async {
              startedFirst = !ownEngineJudged.isCompleted;
              // The command ends only once assay's own engine has judged: a
              // gate that waited for the command first would wait for ever.
              await ownEngineJudged.future.timeout(const Duration(seconds: 30));
              return (exitCode: 0, stdout: reportOf(const []), stderr: '');
            },
          ),
        ),
      );

      expect(run.exitCode, 1);
      expect(startedFirst, isTrue);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/violating.dart:1:35',
      ]);
    });
  });

  group('gate, with a standard analysis command that is a program of the '
      'operating system,', () {
    test("has the program running while assay's own engine judges: a "
        'program is started from the event loop, and the gate lets it '
        'start before its own engine takes the loop', () async {
      final signals = Directory.systemTemp.createTempSync('assay_gate_');
      addTearDown(() => signals.deleteSync(recursive: true));
      final running = File(p.join(signals.path, 'running'));
      // A standard analysis command that says that it runs, and reports
      // nothing.
      final command = File(p.join(signals.path, 'analyze.sh'))
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'touch "${running.path}"\n'
          'echo \'{"version":1,"diagnostics":[]}\'\n',
        );
      Process.runSync('chmod', ['+x', command.path]);
      final rules = RuleRegistry([
        const AvoidNonNullAssertion(),
        _WaitsForTheCommand(running),
      ]);
      final root = await _project(presetPackageWith(rules));

      final run = await runGate(
        root,
        ['--reporter', 'json'],
        setup: RunSetup(
          rules: rules,
          secondEngine: (rules) =>
              SecondEngine(rules: rules, dartExecutable: command.path),
        ),
      );

      expect(run.exitCode, 1);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/violating.dart:1:35',
      ]);
    }, testOn: '!windows');
  });

  group('gate exits with', () {
    test('2 on a configuration error: nothing is judged, no engine is run, '
        'and the result still says that the gate failed, with '
        'configuration_error and the error as the message', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  excluded:\n    - lib/legacy/**\n',
      });
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 2);
      expect(run.result, containsPair('verdict', 'fail'));
      expect(
        run.result,
        containsPair('failedBecause', ['configuration_error']),
      );
      expect(filesOf(run.result), isEmpty);
      expect(analysis.calls, isEmpty);
      expect(run.err, isEmpty);
    });

    test('2 on a usage error, with the usage on standard error and no '
        'result on standard output', () async {
      final root = await _project();

      final unknownScope = await runGate(root, ['--scope', 'everything']);
      final argument = await runGate(root, ['lib']);
      final unknownReporter = await runGate(root, ['--reporter', 'teletype']);

      for (final run in [unknownScope, argument, unknownReporter]) {
        expect(run.exitCode, 2);
        expect(run.out, isEmpty);
        expect(run.err, contains('Usage: assay gate [arguments]'));
      }
      expect(
        unknownScope.err,
        contains('"everything" is not an allowed value'),
      );
      expect(
        argument.err,
        startsWith('`gate` takes no argument, and was given `lib`.'),
      );
      expect(
        unknownReporter.err,
        startsWith('No reporter is named `teletype`.'),
      );
    });

    test('3 when the standard analysis command could not be run: the gate '
        'never passes on what it could not judge', () async {
      final root = await _project({'lib/violating.dart': assertionFixed});

      final run = await runGate(
        root,
        ['--reporter', 'json'],
        setup: RunSetup(
          analysis: RecordedRuns(stderr: 'No pubspec.', exitCode: 64),
        ),
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      expect(
        run.err,
        'assay could not run: The standard analysis command gave no report '
        '(exit code 64: No pubspec.).\n',
      );
    });

    test('3 when the standard analysis command cannot be started', () async {
      final root = await _project({'lib/violating.dart': assertionFixed});

      final run = await runGate(
        root,
        [],
        setup: RunSetup(
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            dartExecutable: p.join(root, 'no_such_dart'),
          ),
        ),
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'assay could not run: The standard analysis command could not be '
          'started with ',
        ),
      );
    });

    test('3 when the standard analysis command does not end within its '
        'time limit', () async {
      final root = await _project({'lib/violating.dart': assertionFixed});

      final run = await runGate(
        root,
        [],
        setup: RunSetup(
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            run: (executable, arguments, {required workingDirectory}) =>
                Completer<ProgramRun>().future,
            timeLimit: const Duration(milliseconds: 40),
          ),
        ),
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      expect(
        run.err,
        'assay could not run: The standard analysis command did not end '
        'within 0.04 seconds and was stopped.\n',
      );
    });
  });

  group("gate, when assay's own engine throws while the standard analysis "
      'command runs,', () {
    test('stops the command it has started, with every process that '
        'command started, and ends with the error of the engine', () async {
      final directory = Directory.systemTemp.createTempSync('assay_tree_');
      addTearDown(() => directory.deleteSync(recursive: true));
      String pidFile(String name) => p.join(directory.path, name);
      // A standard analysis command that starts a child and never ends.
      final hangs = File(p.join(directory.path, 'hangs.sh'))
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'sleep 63 &\n'
          'echo \$! > "${pidFile('child')}"\n'
          'echo \$\$ > "${pidFile('started')}"\n'
          'wait\n',
        );
      Process.runSync('chmod', ['+x', hangs.path]);
      // The engine breaks once the command and its child run.
      final rules = RuleRegistry([_BreaksTheEngine(File(pidFile('started')))]);
      final root = await _project(presetPackageWith(rules));
      final watch = Stopwatch()..start();

      final run = await runGate(
        root,
        [],
        setup: RunSetup(
          rules: rules,
          secondEngine: (rules) =>
              SecondEngine(rules: rules, dartExecutable: hangs.path),
        ),
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      expect(run.err, 'assay could not run: Bad state: The engine broke.\n');
      expect(watch.elapsed, lessThan(const Duration(seconds: 30)));
      for (final name in ['started', 'child']) {
        final process = File(pidFile(name)).readAsStringSync().trim();
        addTearDown(() => Process.runSync('kill', ['-9', process]));
        // The process is gone: no signal can be sent to it any more.
        var gone = false;
        for (var tries = 0; tries < 50 && !gone; tries++) {
          gone = Process.runSync('kill', ['-0', process]).exitCode != 0;
          if (!gone) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        }
        expect(
          gone,
          isTrue,
          reason: 'The process $process, `$name`, still runs.',
        );
      }
    }, testOn: '!windows');

    test('does not wait for a command that never ends', () async {
      final rules = RuleRegistry([_BreaksTheEngine(null)]);
      final root = await _project(presetPackageWith(rules));

      final run = await runGate(
        root,
        [],
        setup: RunSetup(
          rules: rules,
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            run: (executable, arguments, {required workingDirectory}) =>
                Completer<ProgramRun>().future,
          ),
        ),
      ).timeout(const Duration(seconds: 30));

      expect(run.exitCode, 3);
      expect(run.err, 'assay could not run: Bad state: The engine broke.\n');
    });
  });

  group('gate writes its result', () {
    test('with the console reporter to standard output unless it is asked '
        'for another: the full report of the gate, in the plain form where '
        'standard output is no terminal', () async {
      final root = await _project();

      final run = await runGate(root, []);

      expect(run.out, '''
+- assay gate -------------------------------------------------------------------------------------+
| Preset  core                                                                                     |
| Rules   11                                                                                       |
| Files   2 in the whole project                                                                   |
+--------------------------------------------------------------------------------------------------+

+- Violations ----------------------------------------------------------------------- 1 in 1 file -+
|    Line  Rule                      Tier                                                          |
|    ----------------------------------------                                                      |
| lib/violating.dart  1 violation                                                                  |
| x  1:35  avoid_non_null_assertion  blocking                                                      |
+--------------------------------------------------------------------------------------------------+

+- Rules ------------------------------------------------------------------------------------------+
| Rule                      Tier      Count                                                        |
| -----------------------------------------                                                        |
| avoid_non_null_assertion  blocking      1                                                        |
|   The '!' operator throws at run time when the value is null.                                    |
|   -> Handle the null case: test for null, or use '??', '?.' or a null-check pattern.             |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 1 blocking * 0 advisory * 1 of 2 files                                                           |
| -> Next: fix the blocking violations, then run `assay gate` again.                               |
| Files that no change touched are judged only here, in the project judgement: the gate on a       |
| change judges the changed files.                                                                 |
+--------------------------------------------------------------------------------------------------+

Full report: $_projectReport
''');
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), 100);
    });

    test('with colour and Unicode marks when it is asked for them', () async {
      final root = await _project();

      final run = await runGate(root, ['--color', 'always']);

      expect(run.out, contains('\x1B['));
      expect(rowsOfBox(run.out, '✗ FAIL').first, startsWith('1 blocking · '));
    });

    test('with every reporter it is asked for, each to its file or to '
        'standard output', () async {
      final root = await _project();

      final run = await runGate(root, [
        '--reporter',
        'json:build/gate.json',
        '--reporter',
        'console',
      ]);

      expect(run.exitCode, 1);
      expect(run.out, startsWith('+- assay gate -'));
      final written = File(p.join(root, 'build', 'gate.json'));
      expect(written.readAsStringSync(), contains('"command": "gate"'));
    });

    test('and exits with 3 when a report file cannot be written, with the '
        'verdict on standard error', () async {
      final root = await _project();

      final run = await runGate(root, ['--reporter', 'json:lib']);

      expect(run.exitCode, 3);
      expect(
        run.err,
        startsWith('assay could not write the report to `lib`: '),
      );
      expect(run.err, contains('x FAIL  1 blocking * '));
    });
  });

  group('the full report of the gate', () {
    test('is the console form of the result in the plain form, whatever '
        'standard output gets, and closes with the timings of the run: '
        "assay's own engine, the cross-file pass, the standard analysis "
        'command, the merge and the total', () async {
      final root = await _project();

      final run = await runGate(root, [
        '--reporter',
        'json',
        '--color',
        'always',
      ]);

      final report = fullReportOf(root, _projectReport);
      expect(report, startsWith('+- assay gate -'));
      expect(
        rowsOfBox(report, 'assay gate').last,
        'Files   2 in the whole project',
      );
      expect(
        rowsOfBox(report, 'x FAIL').first,
        '1 blocking * 0 advisory * 1 of 2 files',
      );
      expect(nonAsciiIn(report), isEmpty);
      expect(
        report,
        matches(
          RegExp(
            r"\nTimings: assay's engine \d+\.\d s \* cross-file pass \d+\.\d s "
            r'\* project-file checks \d+\.\d s \* standard analysis '
            r'command \d+\.\d s \* merge \d+\.\d s \* total \d+\.\d s\n$',
          ),
        ),
      );
      expect(run.exitCode, 1);
    });

    test('is written for a gate that passes too, and takes the place of '
        'the report of the run before', () async {
      final root = await _project();
      await runGate(root, []);
      File(
        p.join(root, 'lib', 'violating.dart'),
      ).writeAsStringSync(assertionFixed);

      final run = await runGate(root, []);

      expect(run.exitCode, 0);
      final report = fullReportOf(root, _projectReport);
      expect(
        rowsOfBox(report, 'ok PASS').first,
        '0 blocking * 0 advisory * 0 of 2 files',
      );
      expect(report, isNot(contains('avoid_non_null_assertion')));
    });
  });

  group('the full report of the gate, when it cannot be written,', () {
    test('makes the gate exit with 3: standard error names the path and '
        'the cause and shows the verdict, and the result is written all '
        'the same', () async {
      final root = await _project({'.dart_tool/assay/reports': 'no directory'});

      final run = await runGate(root, ['--reporter', 'json']);

      expect(run.exitCode, 3);
      expect(run.result, containsPair('verdict', 'fail'));
      expect(
        run.err,
        startsWith(
          'assay could not write the full report to `$_projectReport`: ',
        ),
      );
      expect(
        run.err,
        endsWith('x FAIL  1 blocking * 0 advisory * 1 of 2 files\n'),
      );
    });
  });

  group('gate, in a project that resolves an assay_lints of another version '
      "than the program's,", () {
    test('warns in one line on standard error and judges all the same: the '
        'warning changes no verdict and no exit code, and is no part of '
        'the message', () async {
      final rules = RuleRegistry(const [AvoidNonNullAssertion()]);
      final root = await _project(presetPackageWith(rules, version: '0.0.1'));

      final run = await runGate(root, [
        '--reporter',
        'json',
      ], setup: RunSetup(rules: rules));

      expect(run.exitCode, 1);
      expect(
        run.err,
        'warning: this program is assay_cli $assayVersion and the project '
        'resolves assay_lints 0.0.1, so the editor and the command line can '
        'disagree. Run `dart pub global activate assay_cli 0.0.1` to bring '
        'them into line.\n',
      );
    });
  });

  group('gate edits no source file and applies no fix:', () {
    test('after a run that fails, every file of the project outside '
        '.dart_tool/assay/ is as it was', () async {
      final root = await _project({
        'lib/broken.dart': doesNotCompile,
        'README.md': '# A project\n',
      });
      bool isOwn(String path) => path.startsWith('.dart_tool/assay/');
      final before = filesBelow(root, isLeftOut: isOwn);

      final run = await runGate(root, []);

      expect(run.exitCode, 1);
      expect(filesBelow(root, isLeftOut: isOwn), before);
      expect(filesBelow(root).keys.where(isOwn), [
        '.dart_tool/assay/reports/gate-project.txt',
      ]);
    });
  });
}

/// A rule that holds assay's own engine, and with it the whole program,
/// until the file [running] exists, which the standard analysis command
/// creates when it runs. It reports a file it judged without the command
/// running beside it.
final class _WaitsForTheCommand extends Rule {
  const _WaitsForTheCommand(this.running);

  final File running;

  @override
  String get name => 'waits_for_the_command';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'The standard analysis command did not run beside the engine.';

  @override
  String get howToFix => 'Start the command before the engine judges.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final waiting = Stopwatch()..start();
    while (!running.existsSync()) {
      if (waiting.elapsed > const Duration(seconds: 10)) {
        return [violationAt(unit, unit.unit)];
      }
      sleep(const Duration(milliseconds: 10));
    }
    return const [];
  }
}

/// A test rule that breaks the engine itself, which nothing catches: it
/// reports a violation, and once it has, it has no tier to give for it
/// when the engine asks. What a rule throws while it judges a file does
/// not end a run, see `engine_failing_rule_test.dart`; this does.
///
/// It reports once the file [started] is there, where it is given one,
/// which says that the standard analysis command runs.
final class _BreaksTheEngine extends Rule {
  _BreaksTheEngine(this.started);

  final File? started;

  /// The files the rule has judged.
  final Set<String> _judged = {};

  @override
  String get name => 'breaks_the_engine';

  @override
  Tier get tier =>
      _judged.isEmpty ? Tier.advisory : throw StateError('The engine broke.');

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'Nothing is wrong.';

  @override
  String get howToFix => 'Nothing is to be done.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final started = this.started;
    for (var tries = 0; tries < 1000 && started != null; tries++) {
      if (started.existsSync() && started.lengthSync() > 0) break;
      sleep(const Duration(milliseconds: 10));
    }
    _judged.add(unit.path);
    return [violationAt(unit, unit.unit)];
  }
}

final class _SaysWhenItJudged extends Rule {
  const _SaysWhenItJudged(this.judged);

  final Completer<void> judged;

  @override
  String get name => 'says_when_it_judged';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'Nothing is wrong.';

  @override
  String get howToFix => 'Nothing is to be done.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (!judged.isCompleted) judged.complete();
    return const [];
  }
}
